import SwiftUI

/// 设计令牌（深色驾驶舱 + Liquid Glass 质感）
enum DS {
    static let accent = Color(red: 0.24, green: 0.88, blue: 0.55)
    static let accentDim = Color(red: 0.16, green: 0.62, blue: 0.40)

    enum Radius {
        static let card: CGFloat = 26
        static let inner: CGFloat = 18
        static let tile: CGFloat = 22
    }

    enum Space {
        static let page: CGFloat = 10
        static let gap: CGFloat = 8
    }

    /// 每个指标的语义色
    static func metricColor(for key: String) -> Color {
        switch key {
        case "speed":
            return Color(red: 0.35, green: 0.96, blue: 0.62)
        case "rpm":
            return Color(red: 0.36, green: 0.62, blue: 1.00)
        case "coolant", "oil", "iat", "ambient":
            return Color(red: 0.30, green: 0.80, blue: 1.00)
        case "voltage":
            return Color(red: 1.00, green: 0.82, blue: 0.30)
        case "fuel", "fuelRate", "instant", "avg":
            return Color(red: 0.25, green: 0.86, blue: 0.76)
        case "boost", "map", "maf", "load", "throttle":
            return Color(red: 0.72, green: 0.56, blue: 1.00)
        case "g":
            return Color(red: 1.00, green: 0.56, blue: 0.36)
        default:
            return accent
        }
    }

    static func num(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// 迷你趋势线（最近 60 个采样点）
struct SparklineView: View {
    let values: [Double]
    var color: Color = DS.accent

    var body: some View {
        Canvas { ctx, size in
            let clean = values.filter { $0.isFinite }
            guard clean.count >= 2, size.width > 4, size.height > 4 else { return }
            var lo = clean.min() ?? 0
            var hi = clean.max() ?? 1
            if hi - lo < 0.0001 {
                hi = lo + 1
                lo = lo - 1
            }
            let w = size.width
            let h = size.height
            var path = Path()
            for (i, v) in clean.enumerated() {
                let x = w * CGFloat(i) / CGFloat(max(1, clean.count - 1))
                let y = h - h * CGFloat((v - lo) / (hi - lo))
                let pt = CGPoint(x: x, y: y)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ctx.stroke(path, with: .color(color.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 18)
        .opacity(values.count >= 2 ? 1 : 0)
    }
}

/// 圆形玻璃图标按钮（44pt 最小点击区域）
struct GlassIconButton: View {
    let systemName: String
    var tint: Color = .primary
    var size: CGFloat = 38
    var label: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .glassCircle()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.isEmpty ? systemName : label)
    }
}
