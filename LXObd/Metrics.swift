import Foundation
import SwiftUI

/// 表盘描述（给 SwiftUI 指针表用）
struct DialSpec {
    var label: String
    var min: Double
    var max: Double
    var major: Int
    var decimals: Int
    var value: Double?
    var redZones: [(Double, Double)]
    var tickLabel: (Double) -> String
    var color: Color = DS.accent
}

struct WidgetInfo: Identifiable {
    let id: String
    let name: String
    let isDial: Bool
    let defSpan: Int
}

enum WidgetCatalog {
    static let all: [WidgetInfo] = [
        WidgetInfo(id: "dial:speed", name: "车速指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:rpm", name: "转速指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:coolant", name: "水温指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:voltage", name: "电压指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:fuel", name: "燃油指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:instant", name: "瞬时油耗指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:throttle", name: "节气门指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:load", name: "负荷指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "dial:iat", name: "进气温度指针表", isDial: true, defSpan: 2),
        WidgetInfo(id: "tile:speed", name: "车速数字格", isDial: false, defSpan: 2),
        WidgetInfo(id: "tile:rpm", name: "转速数字格", isDial: false, defSpan: 2),
        WidgetInfo(id: "tile:coolant", name: "水温数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:voltage", name: "电压数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:throttle", name: "节气门数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:load", name: "负荷数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:iat", name: "进气温度数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:fuel", name: "燃油余量数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:instant", name: "瞬时油耗数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:avg", name: "平均油耗数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:trip", name: "行程里程数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:boost", name: "增压数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:map", name: "歧管压力数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:maf", name: "空气流量数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:afr", name: "空燃比数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:g", name: "G 值数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:oil", name: "机油温度数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:ambient", name: "环境温度数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:runtime", name: "运行时间数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:distClear", name: "清码后里程数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:fuelRate", name: "燃油消耗率数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:stft", name: "短期修正数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:ltft", name: "长期修正数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:timing", name: "点火提前角数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:best", name: "0-100 最佳数字格", isDial: false, defSpan: 1),
        WidgetInfo(id: "tile:brakeBest", name: "刹车距离最佳数字格", isDial: false, defSpan: 1)
    ]

    static func info(_ id: String) -> WidgetInfo? { all.first { $0.id == id } }

    static func key(_ id: String) -> String {
        let parts = id.split(separator: ":")
        return parts.count > 1 ? String(parts[1]) : id
    }

    static let presets: [(name: String, items: [HomeWidget])] = [
        ("经典双表", [HomeWidget(id: "dial:speed", span: 2), HomeWidget(id: "dial:rpm", span: 2)]),
        ("四表盘", [HomeWidget(id: "dial:speed", span: 1), HomeWidget(id: "dial:rpm", span: 1),
                 HomeWidget(id: "dial:coolant", span: 1), HomeWidget(id: "dial:voltage", span: 1)]),
        ("混搭", [HomeWidget(id: "dial:speed", span: 2), HomeWidget(id: "dial:rpm", span: 1),
                HomeWidget(id: "dial:coolant", span: 1), HomeWidget(id: "tile:voltage", span: 2)]),
        ("数据面板", [HomeWidget(id: "tile:speed", span: 2), HomeWidget(id: "tile:rpm", span: 2),
                  HomeWidget(id: "tile:coolant", span: 1), HomeWidget(id: "tile:voltage", span: 1),
                  HomeWidget(id: "tile:fuel", span: 1), HomeWidget(id: "tile:instant", span: 1)])
    ]

    /// 默认 3 个仪表盘分页
    static let defaultPages: [DashboardPage] = [
        DashboardPage(id: "dash", name: "仪表", items: [
            HomeWidget(id: "dial:speed", span: 2),
            HomeWidget(id: "dial:rpm", span: 2),
            HomeWidget(id: "tile:coolant", span: 1),
            HomeWidget(id: "tile:voltage", span: 1),
            HomeWidget(id: "tile:fuel", span: 1),
            HomeWidget(id: "tile:instant", span: 1)
        ]),
        DashboardPage(id: "perf", name: "性能", items: [
            HomeWidget(id: "dial:rpm", span: 2),
            HomeWidget(id: "tile:boost", span: 1),
            HomeWidget(id: "tile:afr", span: 1),
            HomeWidget(id: "tile:throttle", span: 1),
            HomeWidget(id: "tile:load", span: 1),
            HomeWidget(id: "tile:g", span: 1),
            HomeWidget(id: "tile:best", span: 1),
            HomeWidget(id: "tile:brakeBest", span: 1),
            HomeWidget(id: "tile:coolant", span: 1)
        ]),
        DashboardPage(id: "data", name: "数据", items: [
            HomeWidget(id: "tile:speed", span: 2),
            HomeWidget(id: "tile:rpm", span: 2),
            HomeWidget(id: "tile:coolant", span: 1),
            HomeWidget(id: "tile:voltage", span: 1),
            HomeWidget(id: "tile:fuel", span: 1),
            HomeWidget(id: "tile:instant", span: 1),
            HomeWidget(id: "tile:avg", span: 1),
            HomeWidget(id: "tile:trip", span: 1)
        ])
    ]
}

enum Metrics {
    // MARK: 格式化

    static func speedText(_ live: LiveData, _ s: SettingsStore) -> String {
        let v = live.speedKmh
        if v < 0 { return "—" }
        return s.speedUnit == "mph" ? String(Int((v * 0.621371).rounded())) : String(Int(v.rounded()))
    }

    static func voltText(_ live: LiveData) -> String {
        live.voltageV > 0 ? String(format: "%.1f", live.voltageV) : "—"
    }

    static func pressure(_ kpa: Double?, _ s: SettingsStore) -> String {
        guard let k = kpa else { return "—" }
        switch s.pressureUnit {
        case "bar": return String(format: "%.2f", k / 100)
        case "psi": return String(format: "%.1f", k * 0.145038)
        default: return String(Int(k.rounded()))
        }
    }

    static func fmt(_ v: Double, _ unknown: Double) -> String {
        v == unknown ? "—" : String(Int(v.rounded()))
    }

    static func trim(_ v: Double) -> String {
        if v == -1000 { return "—" }
        let n = Int(v.rounded())
        return n > 0 ? "+\(n)" : "\(n)"
    }

    static func runtimeText(_ s: Double) -> String {
        if s < 0 { return "—" }
        let sec = Int(s)
        let h = sec / 3600, m = (sec % 3600) / 60, ss = sec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, ss) : String(format: "%d:%02d", m, ss)
    }

    static func shortDur(_ s: Double) -> String {
        let sec = max(0, Int(s))
        return sec >= 3600 ? String(format: "%dh%02d", sec / 3600, (sec % 3600) / 60) : String(format: "%d:%02d", sec / 60, sec % 60)
    }

    static func clockText(_ s: Double) -> String {
        let sec = max(0, Int(s))
        let h = sec / 3600, m = (sec % 3600) / 60, ss = sec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, ss) : String(format: "%d:%02d", m, ss)
    }

    static func dayLabel(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        if cal.isDateInToday(date) {
            f.dateFormat = "HH:mm"
            return "今天 " + f.string(from: date)
        }
        if cal.isDateInYesterday(date) {
            f.dateFormat = "HH:mm"
            return "昨天 " + f.string(from: date)
        }
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }

    static func mmdd(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd"
        return f.string(from: date)
    }

    static func tripScore(_ live: LiveData) -> Int {
        max(40, min(100, 100 - live.harshAccel * 8 - live.harshBrake * 12))
    }

    // MARK: 值 / 标签 / 表盘

    static func value(for key: String, live: LiveData, s: SettingsStore) -> String {
        switch key {
        case "speed": return speedText(live, s)
        case "rpm": return fmt(live.rpm, -1)
        case "coolant": return fmt(live.coolantC, -127)
        case "voltage": return voltText(live)
        case "throttle": return fmt(live.throttlePct, -1)
        case "load": return fmt(live.loadPct, -1)
        case "iat": return fmt(live.intakeC, -127)
        case "fuel": return fmt(live.fuelPct, -1)
        case "stft": return trim(live.stftPct)
        case "ltft": return trim(live.ltftPct)
        case "oil": return fmt(live.oilC, -127)
        case "ambient": return fmt(live.ambientC, -127)
        case "boost": return pressure(live.boostKpa, s)
        case "map": return pressure(live.mapKpa >= 0 ? live.mapKpa : nil, s)
        case "maf": return live.mafGs >= 0 ? String(format: "%.1f", live.mafGs) : "—"
        case "timing": return live.timingDeg == -1000 ? "—" : String(Int(live.timingDeg.rounded()))
        case "lam": return live.lambda > 0 ? String(format: "%.2f", live.lambda) : "—"
        case "afr": return live.afr > 0 ? String(format: "%.1f", live.afr) : "—"
        case "instant": return live.instantL100 > 0 ? String(format: "%.1f", live.instantL100) : "—"
        case "avg": return live.avgL100 > 0 ? String(format: "%.1f", live.avgL100) : "—"
        case "fuelRate": return live.fuelRateLh > 0 ? String(format: "%.1f", live.fuelRateLh) : "—"
        case "trip": return String(format: "%.1f", live.tripKm)
        case "distClear": return live.distSinceClearKm >= 0 ? String(Int(live.distSinceClearKm.rounded())) : "—"
        case "runtime": return runtimeText(live.runtimeS)
        case "g": return String(format: "%+.2f", live.gValue)
        case "best": return live.accelBest > 0 ? String(format: "%.1f", live.accelBest) : "—"
        case "last": return live.accelTime > 0 ? String(format: "%.1f", live.accelTime) : "—"
        case "brakeBest":
            let b = s.brakeBestBySpeed[String(s.brakeStartSpeed)] ?? 0
            return b > 0 ? String(format: "%.1f", b) : "—"
        case "tripDur": return shortDur(live.tripSeconds)
        case "tripAvgL100": return live.avgL100 > 0 ? String(format: "%.1f", live.avgL100) : "—"
        case "tripAvgSpeed": return (live.tripKm > 0.05 && live.tripSeconds > 5) ? String(Int((live.tripKm / (live.tripSeconds / 3600)).rounded())) : "—"
        case "tripMax": return live.tripMaxSpeed > 0 ? String(Int(live.tripMaxSpeed.rounded())) : "—"
        case "tripCost": return String(format: "%.1f", live.tripFuelL * s.fuelPrice)
        case "tripFuelL": return String(format: "%.2f", live.tripFuelL)
        case "score": return live.tripKm > 0.05 ? String(tripScore(live)) : "—"
        case "harshA": return String(live.harshAccel)
        case "harshB": return String(live.harshBrake)
        default: return "—"
        }
    }

    static func tileLabel(for key: String, s: SettingsStore) -> String {
        switch key {
        case "speed": return "车速 " + s.speedUnit
        case "rpm": return "转速 rpm"
        case "coolant": return "水温 °C"
        case "voltage": return "电压 V"
        case "throttle": return "节气门 %"
        case "load": return "负荷 %"
        case "iat": return "进气温度 °C"
        case "fuel": return "燃油 %"
        case "instant": return "瞬时油耗 L/100km"
        case "avg": return "平均油耗 L/100km"
        case "trip": return "行程里程 km"
        case "boost": return "增压 " + s.pressureUnit
        case "map": return "歧管压力 " + s.pressureUnit
        case "maf": return "空气流量 g/s"
        case "afr": return "空燃比"
        case "g": return "G 值"
        case "oil": return "机油温度 °C"
        case "ambient": return "环境温度 °C"
        case "runtime": return "运行时间"
        case "distClear": return "清码后里程 km"
        case "fuelRate": return "燃油消耗率 L/h"
        case "stft": return "短期修正 %"
        case "ltft": return "长期修正 %"
        case "timing": return "点火提前角 °"
        case "best": return "0-100 最佳 s"
        case "brakeBest": return "\(s.brakeStartSpeed)-0 最佳 m"
        default: return key
        }
    }

    static func dial(for key: String, live: LiveData, s: SettingsStore) -> DialSpec {
        let mph = s.speedUnit == "mph"
        let color = DS.metricColor(for: key)
        switch key {
        case "speed":
            let maxV = mph ? 125.0 : 200.0
            let lim = s.speedLimit > 0 ? (mph ? Double(s.speedLimit) * 0.621371 : Double(s.speedLimit)) : 0
            return DialSpec(label: "车速 " + s.speedUnit, min: 0, max: maxV, major: 10, decimals: 0,
                            value: live.speedKmh < 0 ? nil : (mph ? live.speedKmh * 0.621371 : live.speedKmh),
                            redZones: lim > 0 ? [(lim, maxV)] : [],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "rpm":
            let rh = s.rpmHigh > 0 ? Double(s.rpmHigh) : 7000
            return DialSpec(label: "转速 rpm", min: 0, max: 8000, major: 8, decimals: 0,
                            value: live.rpm < 0 ? nil : live.rpm,
                            redZones: [(rh, 8000)],
                            tickLabel: { String(Int(($0 / 1000).rounded())) }, color: color)
        case "coolant":
            return DialSpec(label: "水温 °C", min: 40, max: 130, major: 9, decimals: 0,
                            value: live.coolantC == -127 ? nil : live.coolantC,
                            redZones: [(s.coolantHigh, 130)],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "voltage":
            return DialSpec(label: "电压 V", min: 10, max: 16, major: 6, decimals: 1,
                            value: live.voltageV > 0 ? live.voltageV : nil,
                            redZones: [(10, s.voltLow), (s.voltHigh, 16)],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "fuel":
            return DialSpec(label: "燃油 %", min: 0, max: 100, major: 4, decimals: 0,
                            value: live.fuelPct < 0 ? nil : live.fuelPct,
                            redZones: [(0, 15)],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "instant":
            return DialSpec(label: "瞬时油耗 L/100km", min: 0, max: 30, major: 6, decimals: 1,
                            value: live.connected ? max(0, live.instantL100 > 0 ? live.instantL100 : 0) : nil,
                            redZones: [],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "throttle":
            return DialSpec(label: "节气门 %", min: 0, max: 100, major: 4, decimals: 0,
                            value: live.throttlePct < 0 ? nil : live.throttlePct, redZones: [],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "load":
            return DialSpec(label: "负荷 %", min: 0, max: 100, major: 4, decimals: 0,
                            value: live.loadPct < 0 ? nil : live.loadPct, redZones: [],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        case "iat":
            return DialSpec(label: "进气温度 °C", min: 0, max: 80, major: 4, decimals: 0,
                            value: live.intakeC == -127 ? nil : live.intakeC, redZones: [],
                            tickLabel: { String(Int($0.rounded())) }, color: color)
        default:
            return DialSpec(label: "", min: 0, max: 1, major: 1, decimals: 0, value: nil, redZones: [], tickLabel: { _ in "" }, color: color)
        }
    }
}
