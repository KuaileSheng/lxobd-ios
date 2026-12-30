import UIKit

/// 轨迹速度着色：蓝 0 → 绿 30 → 黄 60 → 橙 90 → 红 120+ km/h（与原型色标一致）
enum TrackColors {
    static let stops: [(Double, (Double, Double, Double))] = [
        (0, (47, 128, 237)),
        (30, (39, 174, 96)),
        (60, (242, 201, 76)),
        (90, (242, 153, 74)),
        (120, (235, 87, 87))
    ]

    static func speed(_ v: Double) -> UIColor {
        let x = max(0, min(120, v.isFinite ? v : 0))
        for i in 1..<stops.count {
            if x <= stops[i].0 {
                let a = stops[i - 1], b = stops[i]
                let k = (x - a.0) / (b.0 - a.0)
                let r = (a.1.0 + (b.1.0 - a.1.0) * k) / 255
                let g = (a.1.1 + (b.1.1 - a.1.1) * k) / 255
                let bl = (a.1.2 + (b.1.2 - a.1.2) * k) / 255
                return UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(bl), alpha: 1)
            }
        }
        return UIColor(red: 235 / 255, green: 87 / 255, blue: 87 / 255, alpha: 1)
    }
}
