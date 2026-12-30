import SwiftUI

struct TileView: View {
    let label: String
    let value: String
    var big = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.system(size: big ? 34 : 24, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: 22)
    }
}

/// 指针式表盘（SwiftUI Canvas 绘制：背景弧 / 红区 / 数值弧 / 刻度 / 指针 / 中心值）
struct DialGaugeView: View {
    let spec: DialSpec

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Canvas { ctx, sz in
                    let cx = sz.width / 2
                    let cy = sz.height / 2
                    let R = min(sz.width, sz.height) * 0.40
                    let a0 = 135.0
                    let sweep = 270.0
                    let arcW = max(4.0, size * 0.034)

                    func pt(_ ang: Double, _ r: CGFloat) -> CGPoint {
                        let rad = ang * .pi / 180
                        return CGPoint(x: cx + CGFloat(cos(rad)) * r, y: cy + CGFloat(sin(rad)) * r)
                    }
                    func arcPath(_ a1: Double, _ a2: Double, _ r: CGFloat) -> Path {
                        var p = Path()
                        p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                                 startAngle: .degrees(a1), endAngle: .degrees(a2), clockwise: false)
                        return p
                    }

                    // 背景弧
                    ctx.stroke(arcPath(a0, a0 + sweep, R), with: .color(Color(.systemGray4)),
                               style: StrokeStyle(lineWidth: arcW, lineCap: .round))

                    // 红区
                    for z in spec.redZones {
                        let f1 = max(0, min(1, (z.0 - spec.min) / (spec.max - spec.min)))
                        let f2 = max(0, min(1, (z.1 - spec.min) / (spec.max - spec.min)))
                        if f2 - f1 > 0.01 {
                            ctx.stroke(arcPath(a0 + sweep * f1, a0 + sweep * f2, R), with: .color(.red.opacity(0.85)),
                                       style: StrokeStyle(lineWidth: arcW))
                        }
                    }

                    // 数值弧
                    if let v = spec.value {
                        let f = max(0, min(1, (v - spec.min) / (spec.max - spec.min)))
                        if f > 0.004 {
                            ctx.stroke(arcPath(a0, a0 + sweep * f, R), with: .color(.accentColor),
                                       style: StrokeStyle(lineWidth: arcW, lineCap: .round))
                        }
                    }

                    // 刻度
                    let minorN = spec.major * 2
                    for i in 0...minorN {
                        let isMajor = i % 2 == 0
                        let ang = a0 + sweep * Double(i) / Double(minorN)
                        var p = Path()
                        p.move(to: pt(ang, R - size * 0.030))
                        p.addLine(to: pt(ang, R - size * (isMajor ? 0.075 : 0.050)))
                        ctx.stroke(p, with: .color(Color(.secondaryLabel).opacity(isMajor ? 0.9 : 0.45)),
                                   lineWidth: isMajor ? 1.6 : 1.0)
                        if isMajor {
                            let val = spec.min + (spec.max - spec.min) * Double(i / 2) / Double(spec.major)
                            let lab = spec.tickLabel(val)
                            let tp = pt(ang, R - size * 0.125)
                            let text = Text(lab)
                                .font(.system(size: max(8, size * 0.055)))
                                .foregroundColor(Color(.secondaryLabel))
                            ctx.draw(text, at: tp, anchor: .center)
                        }
                    }

                    // 指针
                    if let v = spec.value {
                        let f = max(0, min(1, (v - spec.min) / (spec.max - spec.min)))
                        let ang = a0 + sweep * f
                        let rad = ang * .pi / 180
                        let tip = CGPoint(x: cx + CGFloat(cos(rad)) * (R - size * 0.055),
                                          y: cy + CGFloat(sin(rad)) * (R - size * 0.055))
                        let tail = CGPoint(x: cx - CGFloat(cos(rad)) * (size * 0.030),
                                           y: cy - CGFloat(sin(rad)) * (size * 0.030))
                        var p = Path()
                        p.move(to: tail)
                        p.addLine(to: tip)
                        ctx.stroke(p, with: .color(Color(.label)),
                                   style: StrokeStyle(lineWidth: max(2.5, size * 0.020), lineCap: .round))
                    }

                    // 中心轴
                    let hubD = size * 0.075
                    let hub = CGRect(x: cx - hubD / 2, y: cy - hubD / 2, width: hubD, height: hubD)
                    ctx.fill(Path(ellipseIn: hub), with: .color(.accentColor))
                }

                VStack(spacing: 1) {
                    Text(valueText)
                        .font(.system(size: max(15, size * 0.16), weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(spec.label)
                        .font(.system(size: max(9, size * 0.058)))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: size * 0.72)
                .offset(y: size * 0.13)
            }
        }
    }

    private var valueText: String {
        guard let v = spec.value else { return "—" }
        return spec.decimals > 0 ? String(format: "%.\(spec.decimals)f", v) : String(Int(v.rounded()))
    }
}
