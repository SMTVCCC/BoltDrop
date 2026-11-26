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

// MARK: - 电池 ⇄ 隔空投送 变形
// t = 0 与 Glyph.draw 完全一致；t = 1 是隔空投送标志（圆点 + 2 圈同心弧，底部楔形缺口），全部蓝色。
// 中间过程：电池缩小并淡出到圆心，两条信号弧移到中心、旋转并展开成两圈。

extension Glyph {
    /// 隔空投送圆环的半径（设计坐标）
    static let ringRadii: [CGFloat] = [6.2, 10.6]
    static let ringWidth: CGFloat = 1.9
    static let dotRadius: CGFloat = 2.3

    private static func clamp(_ x: CGFloat) -> CGFloat { max(0, min(1, x)) }
    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    /// 平滑的缓入缓出
    static func ease(_ x: CGFloat) -> CGFloat {
        let t = clamp(x)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
    /// 区间 [a, b] 内的局部进度（已缓动）
    private static func phase(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { ease((t - a) / (b - a)) }

    /// 半径 r 的圆弧在底部缺口处应停在哪个角度：缺口是从圆心出发的楔形，再留出圆头端点的间隙
    private static func halfSweep(_ r: CGFloat) -> CGFloat {
        let wedge: CGFloat = 19 * .pi / 180, clearance: CGFloat = 1.05
        let s = min(0.95, (r * sin(wedge) + clearance) / r)
        return 180 - asin(s) * 180 / .pi
    }

    /// - Parameters:
    ///   - canvas: 设计坐标下的画布大小（电池垂直居中，隔空投送图标以画布中心为圆心）
    static func drawMorph(t: CGFloat, level: CGFloat, ink: NSColor, fill: NSColor, blue: NSColor,
                          bodyHeight bh: CGFloat, canvas: NSSize) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let f = bh / 11
        let oy = (canvas.height - (bh + 2)) / 2
        let body = NSRect(x: 1, y: 1 + oy, width: 17.5, height: bh)
        let C = NSPoint(x: canvas.width / 2, y: canvas.height / 2)
        let tint = phase(t, 0, 0.6)
        let inkT = ink.blended(withFraction: tint, of: blue) ?? blue

        // 1. 电池：向圆心收缩、淡出
        let bShrink = phase(t, 0, 0.62)
        let bAlpha = 1 - phase(t, 0.28, 0.68)
        if bAlpha > 0.001 {
            let scale = lerp(1, 0.22, bShrink)
            let from = NSPoint(x: body.midX, y: body.midY)
            cg.saveGState()
            cg.setAlpha(bAlpha)
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            cg.translateBy(x: lerp(from.x, C.x, bShrink), y: lerp(from.y, C.y, bShrink))
            cg.scaleBy(x: scale, y: scale)
            cg.translateBy(x: -from.x, y: -from.y)

            inkT.setStroke()
            let outline = NSBezierPath(roundedRect: body, xRadius: 3.6, yRadius: 3.6)
            outline.lineWidth = 2
            outline.stroke()

            let inner = body.insetBy(dx: 2.5, dy: 2.5)
            (fill.blended(withFraction: tint, of: blue) ?? blue).setFill()
            let w = max(1.5, inner.width * clamp(level))
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: w, height: inner.height),
                         xRadius: 1.3, yRadius: 1.3).fill()

            let cx = body.midX, cy = body.midY
            let pts: [(CGFloat, CGFloat)] = [(1.2, 7.2), (-4.2, -0.8), (-0.4, -0.8), (-1.6, -7.2), (4.2, 0.8), (0.4, 0.8)]
            let bolt = NSBezierPath()
            bolt.move(to: NSPoint(x: cx + pts[0].0, y: cy + pts[0].1 * f))
            for p in pts.dropFirst() { bolt.line(to: NSPoint(x: cx + p.0, y: cy + p.1 * f)) }
            bolt.close()
            bolt.lineJoinStyle = .round
            bolt.lineWidth = 2.2
            cg.setBlendMode(.destinationOut)
            NSColor.black.setStroke()
            bolt.stroke()
            cg.setBlendMode(.normal)
            inkT.setFill()
            bolt.fill()
            cg.endTransparencyLayer()
            cg.restoreGState()
        }

        func arc(center: NSPoint, r: CGFloat, mid: CGFloat, half: CGFloat, width: CGFloat, color: NSColor) {
            guard half > 0.5, r > 0.1 else { return }
            let p = NSBezierPath()
            p.appendArc(withCenter: center, radius: r, startAngle: mid - half, endAngle: mid + half)
            p.lineWidth = width
            p.lineCapStyle = .round
            color.setStroke()
            p.stroke()
        }

        // 2. 原来的两条信号弧 → 外面两圈：圆心移到中心，从朝右旋转到朝上，并展开到底部缺口
        let arcStart = NSPoint(x: body.maxX + 0.4, y: body.midY)
        let fromR: [CGFloat] = [3.6 * f, 7.0 * f]
        let inner = ringRadii.count - 2
        for i in 0..<2 {
            let p = phase(t, 0.04 * CGFloat(i), 0.9 + 0.1 * CGFloat(i))
            let target = ringRadii[inner + i]
            arc(center: NSPoint(x: lerp(arcStart.x, C.x, p), y: lerp(arcStart.y, C.y, p)),
                r: lerp(fromR[i], target, p), mid: lerp(0, 90, p), half: lerp(50, halfSweep(target), p),
                width: lerp(2.1, ringWidth, p), color: inkT)
        }

        // 3. 内圈由内向外长出（从顶部向两侧展开）
        for i in 0..<inner {
            let p = phase(t, 0.3 + 0.12 * CGFloat(i), 0.85 + 0.15 * CGFloat(i))
            guard p > 0 else { continue }
            let r = ringRadii[i]
            arc(center: C, r: lerp(r * 0.85, r, p), mid: 90, half: halfSweep(r) * p,
                width: ringWidth, color: blue.withAlphaComponent(min(1, p * 2.5)))
        }

        // 4. 中心圆点
        let dp = phase(t, 0.42, 1)
        if dp > 0 {
            let r = dotRadius * dp
            blue.setFill()
            NSBezierPath(ovalIn: NSRect(x: C.x - r, y: C.y - r, width: 2 * r, height: 2 * r)).fill()
        }
    }
}
