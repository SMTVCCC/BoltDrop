import AppKit
import ImageIO
import UniformTypeIdentifiers

// 生成 README 用的图片：docs/menubar.png（三种状态，深/浅色菜单栏）和 docs/morph.gif（拖文件时的变形动画）
// 用法：DocsTool <docs 目录>
// 图形和菜单栏里完全一致（共用 Glyph.drawMorph），参数与 main.swift 里的 BatteryIcon 保持相同。

let outDir = CommandLine.arguments[1]
let canvas = NSSize(width: 28, height: 24.8)
let bodyHeight: CGFloat = 11.8
let blue = NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1)       // systemBlue
let yellow = NSColor(srgbRed: 1.0, green: 0.80, blue: 0.0, alpha: 1)      // systemYellow
let darkBG = NSColor(srgbRed: 0.14, green: 0.14, blue: 0.15, alpha: 1)
let lightBG = NSColor(srgbRed: 0.94, green: 0.94, blue: 0.95, alpha: 1)

func bitmap(_ w: Int, _ h: Int, _ draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// 以 center 为中心、按 scale 倍画一个菜单栏图标
func icon(at center: NSPoint, scale: CGFloat, dark: Bool, lowPower: Bool, morph: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let t = NSAffineTransform()
    t.translateX(by: center.x - canvas.width * scale / 2, yBy: center.y - canvas.height * scale / 2)
    t.scale(by: scale)
    t.concat()
    let ink: NSColor = dark ? .white : .black
    Glyph.drawMorph(t: morph, level: 0.62, ink: ink, fill: lowPower ? yellow : ink, blue: blue,
                    bodyHeight: bodyHeight, canvas: canvas)
    NSGraphicsContext.restoreGraphicsState()
}

func label(_ s: String, center: NSPoint, dark: Bool, size: CGFloat) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size),
        .foregroundColor: dark ? NSColor(white: 0.72, alpha: 1) : NSColor(white: 0.42, alpha: 1),
    ]
    let str = NSAttributedString(string: s, attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: center.x - sz.width / 2, y: center.y - sz.height / 2))
}

func write(_ rep: NSBitmapImageRep, _ name: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
}

// MARK: menubar.png —— 关闭 / 低电量模式 / 拖动文件，左深右浅
do {
    let W = 1040, H = 240
    let states: [(String, Bool, CGFloat)] = [("Off", false, 0), ("Low Power", true, 0), ("Dragging files", false, 1)]
    let rep = bitmap(W, H) {
        for half in 0..<2 {
            let dark = half == 0
            let x0 = CGFloat(half) * CGFloat(W) / 2
            (dark ? darkBG : lightBG).setFill()
            NSRect(x: x0, y: 0, width: CGFloat(W) / 2, height: CGFloat(H)).fill()
            for (i, s) in states.enumerated() {
                let cx = x0 + 90 + CGFloat(i) * 170
                icon(at: NSPoint(x: cx, y: 142), scale: 3.6, dark: dark, lowPower: s.1, morph: s.2)
                label(s.0, center: NSPoint(x: cx, y: 70), dark: dark, size: 21)
            }
        }
    }
    write(rep, "menubar.png")
}

// MARK: morph.gif —— 电池 → 隔空投送 → 电池，深浅色并排
do {
    let W = 520, H = 160, fps = 50
    func frames(_ seconds: Double) -> Int { Int(seconds * Double(fps)) }
    // 与 MorphAnimator 相同的时长：变形 0.46 秒，变回 0.38 秒
    var ts: [CGFloat] = []
    ts += Array(repeating: 0, count: frames(0.8))
    ts += (1...frames(0.46)).map { CGFloat($0) / CGFloat(frames(0.46)) }
    ts += Array(repeating: 1, count: frames(1.0))
    ts += (1...frames(0.38)).map { 1 - CGFloat($0) / CGFloat(frames(0.38)) }

    let url = URL(fileURLWithPath: "\(outDir)/morph.gif") as CFURL
    let dest = CGImageDestinationCreateWithURL(url, UTType.gif.identifier as CFString, ts.count, nil)!
    CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / Double(fps)]] as CFDictionary
    for t in ts {
        let rep = bitmap(W, H) {
            for half in 0..<2 {
                let dark = half == 0
                let x0 = CGFloat(half) * CGFloat(W) / 2
                (dark ? darkBG : lightBG).setFill()
                NSRect(x: x0, y: 0, width: CGFloat(W) / 2, height: CGFloat(H)).fill()
                icon(at: NSPoint(x: x0 + CGFloat(W) / 4, y: CGFloat(H) / 2), scale: 4.4, dark: dark, lowPower: false, morph: t)
            }
        }
        CGImageDestinationAddImage(dest, rep.cgImage!, frameProps)
    }
    precondition(CGImageDestinationFinalize(dest))
}
print("已生成 \(outDir)/menubar.png、morph.gif")
