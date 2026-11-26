import AppKit
import SwiftUI
import IOKit.ps
import ServiceManagement
import QuartzCore

// MARK: - 设置存储

enum Keys {
    static let autoOnEnabled = "autoOnEnabled"
    static let autoOnThreshold = "autoOnThreshold"
    static let autoOffEnabled = "autoOffEnabled"
    static let autoOffThreshold = "autoOffThreshold"
    static let didFirstLaunch = "didFirstLaunch"
}

let defaults = UserDefaults.standard

// MARK: - 电池信息（IOKit，事件驱动，无轮询）

struct BatteryInfo {
    var level: Int = 100
    var hasBattery = false
    var onAC = true
    var charging = false

    static func read() -> BatteryInfo {
        var info = BatteryInfo()
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return info }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            info.hasBattery = true
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            info.level = max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur
            info.onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            info.charging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
        return info
    }
}

// MARK: - 低电量模式控制

enum PowerMode {
    static let sudoersPath = "/etc/sudoers.d/boltdrop-lowpowermode"

    static var isOn: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    static func setViaSudo(_ on: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "lowpowermode", on ? "1" : "0"]) == 0
    }

    static var isAuthorized: Bool { FileManager.default.fileExists(atPath: sudoersPath) }

    /// 一次性授权：写入只允许切换低电量模式的 sudoers 规则（需要输入一次管理员密码）
    static func authorize() -> Bool {
        let user = NSUserName()
        let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1\n"
        let tmp = NSTemporaryDirectory() + "boltdrop-sudoers"
        do { try rule.write(toFile: tmp, atomically: true, encoding: .utf8) } catch { return false }
        let cmd = "/usr/sbin/visudo -cf '\(tmp)' && /usr/bin/install -m 0440 -o root -g wheel '\(tmp)' '\(sudoersPath)'; rc=$?; /bin/rm -f '\(tmp)'; exit $rc"
        let script = "do shell script \"\(cmd)\" with prompt \"BoltDrop 切换低电量模式需要一次授权，之后切换无需再输入密码。\" with administrator privileges"
        var err: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&err)
        return err == nil && isAuthorized
    }

    static func set(_ on: Bool, interactive: Bool) -> Bool {
        if setViaSudo(on) { return true }
        guard interactive else { return false }
        NSApp.activate(ignoringOtherApps: true)
        guard authorize() else { return false }
        return setViaSudo(on)
    }
}

// MARK: - 开机启动

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { NSLog("LoginItem: \(error)") }
    }
}

// MARK: - 菜单栏图标（图形见 Glyph.swift）
// 省电时电量填充变黄；任何地方开始拖动文件时，平滑变形成蓝色的隔空投送标志，松手后变回

enum BatteryIcon {
    static let k: CGFloat = 0.9
    static let bodyHeight: CGFloat = 11.8   // 比默认 11 稍高，菜单栏里不显得扁
    static let canvas = NSSize(width: 28, height: 24.8)   // 设计坐标；高度留给隔空投送圆环
    static let size = NSSize(width: canvas.width * k, height: canvas.height * k)
    static let blue = NSColor.systemBlue

    /// - Parameter morph: 0 = 电池，1 = 隔空投送
    static func make(level: Int, lowPower: Bool, morph: CGFloat = 0, button: NSView?) -> NSImage {
        let frac = CGFloat(max(0, min(100, level))) / 100
        let colored = lowPower || morph > 0
        let img = NSImage(size: size, flipped: false) { [weak button] _ in
            let draw = {
                let t = NSAffineTransform(); t.scale(by: k); t.concat()
                let ink: NSColor = colored ? NSColor.labelColor.withAlphaComponent(1) : .black
                Glyph.drawMorph(t: morph, level: frac, ink: ink, fill: lowPower ? .systemYellow : ink,
                                blue: blue, bodyHeight: bodyHeight, canvas: canvas)
            }
            // 彩色图需要按菜单栏当前的深/浅色来画
            if colored, let button { button.effectiveAppearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
            return true
        }
        img.isTemplate = !colored
        img.accessibilityDescription = "BoltDrop"
        return img
    }
}

// MARK: - 全局文件拖动检测
// 不需要辅助功能权限：只监听鼠标按下，按住期间以 30Hz 查看系统拖放剪贴板是否出现了文件，松开即停止。
// 平时完全不轮询。

final class FileDragWatcher {
    var onChange: (Bool) -> Void = { _ in }
    private(set) var active = false
    private var monitors: [Any] = []
    private var timer: Timer?
    private var startCount = 0
    private let pb = NSPasteboard(name: .drag)
    private static let fileTypes: Set<NSPasteboard.PasteboardType> = [
        .fileURL, NSPasteboard.PasteboardType("NSFilenamesPboardType"),
        NSPasteboard.PasteboardType("com.apple.NSFilePromiseItemMetaData"),
        NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url"),
    ]

    func start() {
        let down: (NSEvent) -> Void = { [weak self] _ in self?.mouseDown() }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: down) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { down($0); return $0 }) { monitors.append(m) }
    }

    private func mouseDown() {
        startCount = pb.changeCount
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func poll() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            timer?.invalidate(); timer = nil
            set(false)
            return
        }
        if !active, pb.changeCount != startCount,
           let types = pb.types, !Self.fileTypes.isDisjoint(with: types) {
            set(true)
        }
    }

    private func set(_ on: Bool) {
        guard on != active else { return }
        active = on
        onChange(on)
    }
}

/// 以显示器刷新率推进 0...1 的变形进度
final class MorphAnimator {
    private(set) var value: CGFloat = 0
    private var target: CGFloat = 0
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    var onFrame: () -> Void = {}

    func animate(to t: CGFloat) {
        target = t
        guard timer == nil, value != target else { return }
        last = CACurrentMediaTime()
        let tm = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    private func step() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(now - last); last = now
        let duration: CGFloat = target > value ? 0.46 : 0.38
        let d = dt / duration
        value = target > value ? min(target, value + d) : max(target, value - d)
        onFrame()
        if value == target { timer?.invalidate(); timer = nil }
    }
}

// MARK: - 共享状态（供设置窗口显示）

final class AppState: ObservableObject {
    static let shared = AppState()
    @Published var lowPower = PowerMode.isOn
    @Published var battery = BatteryInfo.read()
    @Published var lastError: String?
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?
    var lastLevel: Int?
    var runLoopSource: CFRunLoopSource?
    let dragWatcher = FileDragWatcher()
    let morph = MorphAnimator()
    let state = AppState.shared

    func applicationDidFinishLaunching(_ note: Notification) {
        defaults.register(defaults: [
            Keys.autoOnEnabled: true, Keys.autoOnThreshold: 25,
            Keys.autoOffEnabled: true, Keys.autoOffThreshold: 80,
        ])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            // 把文件拖到图标上 → 隔空投送
            b.window?.registerForDraggedTypes([.fileURL])
            b.window?.delegate = self
        }

        // 任何地方开始拖文件 → 图标变成隔空投送；松手 → 变回电池
        morph.onFrame = { [weak self] in self?.refreshIcon() }
        dragWatcher.onChange = { [weak self] on in self?.morph.animate(to: on ? 1 : 0) }
        dragWatcher.start()

        // 系统低电量模式变化通知（包括在系统设置里手动切换）
        NotificationCenter.default.addObserver(self, selector: #selector(powerStateChanged),
            name: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil)

        // 电池变化通知：只在电量/电源状态变化时被系统唤醒
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<AppDelegate>.fromOpaque(ctx).takeUnretainedValue().batteryChanged()
        }, ctx)?.takeRetainedValue() {
            runLoopSource = src
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        }

        if !defaults.bool(forKey: Keys.didFirstLaunch) {
            defaults.set(true, forKey: Keys.didFirstLaunch)
            LoginItem.set(true)
            showSettings()
        }

        refreshIcon()
        batteryChanged()
    }

    // 从“应用程序”里再次打开 → 显示设置窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    @objc func powerStateChanged() {
        DispatchQueue.main.async {
            self.state.lowPower = PowerMode.isOn
            self.refreshIcon()
        }
    }

    func batteryChanged() {
        let info = BatteryInfo.read()
        state.battery = info
        defer { lastLevel = info.level; refreshIcon() }
        guard info.hasBattery else { return }

        let lvl = info.level
        let low = defaults.integer(forKey: Keys.autoOnThreshold)
        let high = defaults.integer(forKey: Keys.autoOffThreshold)
        let on = PowerMode.isOn

        // 只在“跨过阈值”时触发，避免和手动切换打架
        if defaults.bool(forKey: Keys.autoOnEnabled), !on, lvl <= low, (lastLevel ?? Int.max) > low {
            apply(true, interactive: false)
        } else if defaults.bool(forKey: Keys.autoOffEnabled), on, lvl >= high, (lastLevel ?? Int.min) < high {
            apply(false, interactive: false)
        }
    }

    func apply(_ on: Bool, interactive: Bool) {
        if PowerMode.set(on, interactive: interactive) {
            state.lastError = nil
        } else if interactive {
            state.lastError = "没有完成授权，未能切换。"
        }
        state.lowPower = PowerMode.isOn
        refreshIcon()
    }

    func toggle() { apply(!PowerMode.isOn, interactive: true) }

    @objc func statusClicked(_ sender: NSStatusBarButton) {
        guard let e = NSApp.currentEvent else { return }
        if e.type == .rightMouseUp || e.modifierFlags.contains(.control) {
            showMenu()
        } else {
            toggle()
        }
    }

    func showMenu() {
        let m = NSMenu()
        let b = state.battery
        let head = NSMenuItem(title: b.hasBattery ? "电池 \(b.level)%\(b.onAC ? " · 已接电源" : "")" : "未检测到电池", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        m.addItem(.separator())
        let t = NSMenuItem(title: PowerMode.isOn ? "关闭省电模式" : "开启省电模式", action: #selector(menuToggle), keyEquivalent: "")
        t.target = self
        m.addItem(t)
        let s = NSMenuItem(title: "设置…", action: #selector(menuSettings), keyEquivalent: ",")
        s.target = self
        m.addItem(s)
        m.addItem(.separator())
        let q = NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        m.addItem(q)
        statusItem.menu = m
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc func menuToggle() { toggle() }
    @objc func menuSettings() { showSettings() }

    func refreshIcon() {
        guard let b = statusItem?.button else { return }
        let on = PowerMode.isOn
        let lvl = state.battery.level
        b.image = BatteryIcon.make(level: lvl, lowPower: on, morph: morph.value, button: b)
        b.imagePosition = .imageOnly
        b.toolTip = "BoltDrop · 低电量模式\(on ? "已开启" : "已关闭")（\(lvl)%）\n单击切换，右键打开菜单，拖入文件可隔空投送"
    }

    func showSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 330),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "BoltDrop"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: SettingsView(toggle: { [weak self] in self?.toggle() }))
            w.center()
            settingsWindow = w
        }
        state.battery = BatteryInfo.read()
        state.lowPower = PowerMode.isOn
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // 关闭窗口时释放视图，后台只剩菜单栏图标
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        DispatchQueue.main.async { self.settingsWindow = nil }
    }
}

// MARK: - 拖文件到菜单栏图标 → 隔空投送

extension AppDelegate: NSDraggingDestination {
    func fileURLs(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !fileURLs(sender).isEmpty else { return [] }
        morph.animate(to: 1)   // 兜底：万一全局检测没触发
        return .copy
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(sender).isEmpty ? [] : .copy
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        if !dragWatcher.active { morph.animate(to: 0) }
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if !dragWatcher.active { morph.animate(to: 0) }
        let urls = fileURLs(sender)
        guard !urls.isEmpty, let airdrop = NSSharingService(named: .sendViaAirDrop) else { return false }
        // 拖放结束后再弹出隔空投送窗口
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            if airdrop.canPerform(withItems: urls) {
                airdrop.perform(withItems: urls)
            } else {
                let a = NSAlert()
                a.messageText = "无法使用隔空投送"
                a.informativeText = "打开蓝牙和 Wi-Fi，再试一次。"
                a.runModal()
            }
        }
        return true
    }
}

// MARK: - 设置界面

struct SettingsView: View {
    @ObservedObject var state = AppState.shared
    let toggle: () -> Void

    @AppStorage(Keys.autoOnEnabled) var autoOn = true
    @AppStorage(Keys.autoOnThreshold) var low = 25
    @AppStorage(Keys.autoOffEnabled) var autoOff = true
    @AppStorage(Keys.autoOffThreshold) var high = 80
    @State var loginItem = LoginItem.isOn

    var batteryText: String {
        let b = state.battery
        guard b.hasBattery else { return "未检测到电池" }
        return "电池 \(b.level)% · " + (b.charging ? "正在充电" : b.onAC ? "已接电源" : "使用电池")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("低电量模式").font(.system(size: 15, weight: .semibold))
                    Text(batteryText).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { state.lowPower }, set: { _ in toggle() }))
                    .toggleStyle(.switch).tint(.yellow).labelsHidden()
            }
            if let err = state.lastError {
                Text(err).font(.system(size: 12)).foregroundStyle(.red)
            }
            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Toggle("电量低于时自动开启", isOn: $autoOn)
                    Spacer()
                    Text("\(low)%").monospacedDigit().fontWeight(.medium)
                }
                Slider(value: Binding(get: { Double(low) }, set: { low = min(Int($0), high - 5) }), in: 5...95, step: 5)
                    .disabled(!autoOn)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Toggle("电量高于时自动关闭", isOn: $autoOff)
                    Spacer()
                    Text("\(high)%").monospacedDigit().fontWeight(.medium)
                }
                Slider(value: Binding(get: { Double(high) }, set: { high = max(Int($0), low + 5) }), in: 5...100, step: 5)
                    .disabled(!autoOff)
            }
            Divider()

            Toggle("开机自动启动", isOn: Binding(get: { loginItem }, set: {
                LoginItem.set($0); loginItem = LoginItem.isOn
            }))
            Text("单击菜单栏图标切换低电量模式，右键打开菜单，拖动文件时图标会变成隔空投送，放到图标上即可发送。后台不轮询，只在电量变化时由系统唤醒。")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { loginItem = LoginItem.isOn }
    }
}

// MARK: - 入口

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
