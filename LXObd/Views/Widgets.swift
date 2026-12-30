import SwiftUI

/// 数据瓦片（语义色圆点 + 大数字 + 可选迷你趋势线）
struct TileView: View {
    let label: String
    let value: String
    var big = false
    var accent: Color = DS.accent
    var spark: [Double] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6)
                Text(label)
                    .font(.system(size: big ? 13 : 11.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(value)
                .font(DS.num(big ? 36 : 26))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            if !spark.isEmpty && !big {
                SparklineView(values: spark, color: accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: DS.Radius.tile)
        .accessibilityElement(children: .combine)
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
                    let arcW = max(5.0, size * 0.045)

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
                    ctx.stroke(arcPath(a0, a0 + sweep, R), with: .color(Color.primary.opacity(0.12)),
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
                            ctx.stroke(arcPath(a0, a0 + sweep * f, R), with: .color(spec.color),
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
                        p.addLine(to: pt(ang, R - size * (isMajor ? 0.080 : 0.052)))
                        ctx.stroke(p, with: .color(Color.primary.opacity(isMajor ? 0.75 : 0.35)),
                                   lineWidth: isMajor ? 1.6 : 1.0)
                        if isMajor {
                            let val = spec.min + (spec.max - spec.min) * Double(i / 2) / Double(spec.major)
                            let lab = spec.tickLabel(val)
                            let tp = pt(ang, R - size * 0.135)
                            let text = Text(lab)
                                .font(.system(size: max(8, size * 0.052), weight: .medium, design: .rounded))
                                .foregroundColor(Color.secondary)
                            ctx.draw(text, at: tp, anchor: .center)
                        }
                    }

                    // 指针
                    if let v = spec.value {
                        let f = max(0, min(1, (v - spec.min) / (spec.max - spec.min)))
                        let ang = a0 + sweep * f
                        let rad = ang * .pi / 180
                        let tip = CGPoint(x: cx + CGFloat(cos(rad)) * (R - size * 0.060),
                                          y: cy + CGFloat(sin(rad)) * (R - size * 0.060))
                        let tail = CGPoint(x: cx - CGFloat(cos(rad)) * (size * 0.032),
                                           y: cy - CGFloat(sin(rad)) * (size * 0.032))
                        var p = Path()
                        p.move(to: tail)
                        p.addLine(to: tip)
                        ctx.stroke(p, with: .color(Color.primary),
                                   style: StrokeStyle(lineWidth: max(2.5, size * 0.020), lineCap: .round))
                    }

                    // 中心轴
                    let hubD = size * 0.075
                    let hub = CGRect(x: cx - hubD / 2, y: cy - hubD / 2, width: hubD, height: hubD)
                    ctx.fill(Path(ellipseIn: hub), with: .color(spec.color))
                }

                VStack(spacing: 1) {
                    Text(valueText)
                        .font(DS.num(max(15, size * 0.165)))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(spec.label)
                        .font(.system(size: max(9, size * 0.055), weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: size * 0.72)
                .offset(y: size * 0.14)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.label)
        .accessibilityValue(valueText)
    }

    private var valueText: String {
        guard let v = spec.value else { return "—" }
        return spec.decimals > 0 ? String(format: "%.\(spec.decimals)f", v) : String(Int(v.rounded()))
    }
}
