import AppKit

/// BoltDrop 的标志图形：电池 + 镂空闪电 + 隔空投送信号弧。
/// 菜单栏图标和应用图标共用这一份绘制代码，保证两者完全一致。
/// 设计坐标系为 27×13，调用方负责缩放与平移。
enum Glyph {
    static let designSize = NSSize(width: 27, height: 13)

    /// - Parameters:
    ///   - level: 电量 0...1
    ///   - ink: 外框、闪电、信号弧的颜色
    ///   - fill: 电量填充颜色
    ///   - arcs: 信号弧颜色（默认同 ink）
    ///   - background: 闪电周围的描边留白颜色；nil 表示镂空成透明（菜单栏用）
    ///   - bodyHeight: 电池高度（默认 11）；调高会让整体更“饱满”，闪电和信号弧同比例拉高
    static func draw(level: CGFloat, ink: NSColor, fill: NSColor, arcs: NSColor? = nil, background: NSColor? = nil,
                     bodyHeight: CGFloat = 11) {
        let f = bodyHeight / 11
        let body = NSRect(x: 1, y: 1, width: 17.5, height: bodyHeight)

        // 电池外框
        ink.setStroke()
        let outline = NSBezierPath(roundedRect: body, xRadius: 3.6, yRadius: 3.6)
        outline.lineWidth = 2
        outline.stroke()

        // 电量填充
        let inner = body.insetBy(dx: 2.5, dy: 2.5)
        fill.setFill()
        let w = max(1.5, inner.width * max(0, min(1, level)))
        NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: w, height: inner.height),
                     xRadius: 1.3, yRadius: 1.3).fill()

        // 闪电：先描一圈留白，再实心填充
        let cx = body.midX, cy = body.midY
        let pts: [(CGFloat, CGFloat)] = [(1.2, 7.2), (-4.2, -0.8), (-0.4, -0.8), (-1.6, -7.2), (4.2, 0.8), (0.4, 0.8)]
        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: cx + pts[0].0, y: cy + pts[0].1 * f))
        for p in pts.dropFirst() { bolt.line(to: NSPoint(x: cx + p.0, y: cy + p.1 * f)) }
        bolt.close()
        bolt.lineJoinStyle = .round
        bolt.lineWidth = 2.2
        let gc = NSGraphicsContext.current
        if let background {
            background.setStroke()
            bolt.stroke()
        } else {
            gc?.compositingOperation = .destinationOut
            NSColor.black.setStroke()
            bolt.stroke()
            gc?.compositingOperation = .sourceOver
        }
        ink.setFill()
        bolt.fill()

        // 隔空投送信号弧
        (arcs ?? ink).setStroke()
        let c = NSPoint(x: body.maxX + 0.4, y: body.midY)
        for r: CGFloat in [3.6 * f, 7.0 * f] {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: c, radius: r, startAngle: -50, endAngle: 50)
            arc.lineWidth = 2.1
            arc.lineCapStyle = .round
            arc.stroke()
        }
    }
}
