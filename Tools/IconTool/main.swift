import AppKit

// 生成应用图标 PNG：纯白底板 + 与菜单栏完全相同的 Glyph（深色线条、黄色电量）
// 用法：IconTool <输出.png> <像素尺寸>
let out = CommandLine.arguments[1]
let size = Int(CommandLine.arguments[2])!
let s = CGFloat(size)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// 底板（macOS 图标网格：四周留 10%）
let inset = s * 0.1
let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
let plateColor = NSColor.white
plateColor.setFill()
NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225).fill()
// 极细描边，让白底在白色背景上也有边界
NSColor.black.withAlphaComponent(0.08).setStroke()
let edge = NSBezierPath(roundedRect: rect.insetBy(dx: s * 0.002, dy: s * 0.002), xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
edge.lineWidth = s * 0.004
edge.stroke()

// Glyph 居中，宽度约为底板的 64%
let k = rect.width * 0.64 / Glyph.designSize.width
let gw = 26.9 * k, gh = Glyph.designSize.height * k   // 26.9 = 信号弧最右端
let t = NSAffineTransform()
t.translateX(by: rect.midX - gw / 2, yBy: rect.midY - gh / 2)
t.scale(by: k)
t.concat()
Glyph.draw(level: 1.0,
           ink: NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1),
           fill: NSColor(srgbRed: 1.0, green: 0.80, blue: 0.0, alpha: 1),
           background: plateColor)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
