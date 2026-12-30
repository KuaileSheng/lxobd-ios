import Foundation
import SwiftUI

/// 设置（UserDefaults 持久化；兼容 v1.1 旧存档自动迁移）
final class SettingsStore: ObservableObject {
    @Published var appearance: String = "dark" { didSet { save() } }   // dark / light / system
    @Published var pressureUnit: String = "kPa" { didSet { save() } }      // kPa / bar / psi
    @Published var speedUnit: String = "km/h" { didSet { save() } }        // km/h / mph
    @Published var coolantHigh: Double = 105 { didSet { save() } }
    @Published var voltLow: Double = 12.0 { didSet { save() } }
    @Published var voltHigh: Double = 15.0 { didSet { save() } }
    @Published var speedLimit: Int = 120 { didSet { save() } }
    @Published var rpmHigh: Int = 6000 { didSet { save() } }
    @Published var beep: Bool = true { didSet { save() } }
    @Published var fuelPrice: Double = 7.85 { didSet { save() } }
    @Published var autoTrip: Bool = true { didSet { save() } }
    @Published var engineOffEndDelay: Double = 180 { didSet { save() } }   // 熄火后多少秒自动结束行程
    @Published var engineOffDisconnect: Bool = true { didSet { save() } }
    @Published var autoConnect: Bool = true { didSet { save() } }
    @Published var autoReconnect: Bool = true { didSet { save() } }
    @Published var autoReadDtc: Bool = true { didSet { save() } }
    @Published var pollLite: Bool = false { didSet { save() } }
    @Published var mapStyle: String = "standard" { didSet { save() } }     // standard / hybrid
    @Published var accelBest: Double = 0 { didSet { save() } }
    @Published var brakeBestM: Double = 0 { didSet { save() } }
    @Published var dashboardPages: [DashboardPage] = WidgetCatalog.defaultPages { didSet { save() } }

    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    private struct Snapshot: Codable {
        var appearance: String
        var pressureUnit: String
        var speedUnit: String
        var coolantHigh: Double
        var voltLow: Double
        var voltHigh: Double
        var speedLimit: Int
        var rpmHigh: Int
        var beep: Bool
        var fuelPrice: Double
        var autoTrip: Bool
        var engineOffEndDelay: Double
        var engineOffDisconnect: Bool
        var autoConnect: Bool
        var autoReconnect: Bool
        var autoReadDtc: Bool
        var pollLite: Bool
        var mapStyle: String
        var accelBest: Double
        var brakeBestM: Double
        var dashboardPages: [DashboardPage]
        // 旧版字段（只用于读取迁移）
        var darkMode: Bool?
        var homeWidgets: [HomeWidget]?

        enum CodingKeys: String, CodingKey {
            case appearance, pressureUnit, speedUnit, coolantHigh, voltLow, voltHigh
            case speedLimit, rpmHigh, beep, fuelPrice, autoTrip, engineOffEndDelay
            case engineOffDisconnect, autoConnect, autoReconnect, autoReadDtc, pollLite
            case mapStyle, accelBest, brakeBestM, dashboardPages, darkMode, homeWidgets
        }

        init(appearance: String, pressureUnit: String, speedUnit: String,
             coolantHigh: Double, voltLow: Double, voltHigh: Double,
             speedLimit: Int, rpmHigh: Int, beep: Bool, fuelPrice: Double,
             autoTrip: Bool, engineOffEndDelay: Double, engineOffDisconnect: Bool,
             autoConnect: Bool, autoReconnect: Bool, autoReadDtc: Bool, pollLite: Bool,
             mapStyle: String, accelBest: Double, brakeBestM: Double,
             dashboardPages: [DashboardPage], darkMode: Bool?, homeWidgets: [HomeWidget]?) {
            self.appearance = appearance
            self.pressureUnit = pressureUnit
            self.speedUnit = speedUnit
            self.coolantHigh = coolantHigh
            self.voltLow = voltLow
            self.voltHigh = voltHigh
            self.speedLimit = speedLimit
            self.rpmHigh = rpmHigh
            self.beep = beep
            self.fuelPrice = fuelPrice
            self.autoTrip = autoTrip
            self.engineOffEndDelay = engineOffEndDelay
            self.engineOffDisconnect = engineOffDisconnect
            self.autoConnect = autoConnect
            self.autoReconnect = autoReconnect
            self.autoReadDtc = autoReadDtc
            self.pollLite = pollLite
            self.mapStyle = mapStyle
            self.accelBest = accelBest
            self.brakeBestM = brakeBestM
            self.dashboardPages = dashboardPages
            self.darkMode = darkMode
            self.homeWidgets = homeWidgets
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let a = try c.decodeIfPresent(String.self, forKey: .appearance) {
                appearance = a
            } else if let dm = try c.decodeIfPresent(Bool.self, forKey: .darkMode) {
                appearance = dm ? "dark" : "light"
            } else {
                appearance = "dark"
            }
            pressureUnit = try c.decodeIfPresent(String.self, forKey: .pressureUnit) ?? "kPa"
            speedUnit = try c.decodeIfPresent(String.self, forKey: .speedUnit) ?? "km/h"
            coolantHigh = try c.decodeIfPresent(Double.self, forKey: .coolantHigh) ?? 105
            voltLow = try c.decodeIfPresent(Double.self, forKey: .voltLow) ?? 12.0
            voltHigh = try c.decodeIfPresent(Double.self, forKey: .voltHigh) ?? 15.0
            speedLimit = try c.decodeIfPresent(Int.self, forKey: .speedLimit) ?? 120
            rpmHigh = try c.decodeIfPresent(Int.self, forKey: .rpmHigh) ?? 6000
            beep = try c.decodeIfPresent(Bool.self, forKey: .beep) ?? true
            fuelPrice = try c.decodeIfPresent(Double.self, forKey: .fuelPrice) ?? 7.85
            autoTrip = try c.decodeIfPresent(Bool.self, forKey: .autoTrip) ?? true
            engineOffEndDelay = try c.decodeIfPresent(Double.self, forKey: .engineOffEndDelay) ?? 180
            engineOffDisconnect = try c.decodeIfPresent(Bool.self, forKey: .engineOffDisconnect) ?? true
            autoConnect = try c.decodeIfPresent(Bool.self, forKey: .autoConnect) ?? true
            autoReconnect = try c.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? true
            autoReadDtc = try c.decodeIfPresent(Bool.self, forKey: .autoReadDtc) ?? true
            pollLite = try c.decodeIfPresent(Bool.self, forKey: .pollLite) ?? false
            mapStyle = try c.decodeIfPresent(String.self, forKey: .mapStyle) ?? "standard"
            accelBest = try c.decodeIfPresent(Double.self, forKey: .accelBest) ?? 0
            brakeBestM = try c.decodeIfPresent(Double.self, forKey: .brakeBestM) ?? 0
            if let pages = try c.decodeIfPresent([DashboardPage].self, forKey: .dashboardPages), !pages.isEmpty {
                dashboardPages = pages
            } else if let hw = try c.decodeIfPresent([HomeWidget].self, forKey: .homeWidgets), !hw.isEmpty {
                var pages = WidgetCatalog.defaultPages
                pages[0].items = hw
                dashboardPages = pages
            } else {
                dashboardPages = WidgetCatalog.defaultPages
            }
            darkMode = try c.decodeIfPresent(Bool.self, forKey: .darkMode)
            homeWidgets = try c.decodeIfPresent([HomeWidget].self, forKey: .homeWidgets)
        }
    }

    private static let key = "lxobd.settings.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: SettingsStore.key),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        appearance = s.appearance
        pressureUnit = s.pressureUnit
        speedUnit = s.speedUnit
        coolantHigh = s.coolantHigh
        voltLow = s.voltLow
        voltHigh = s.voltHigh
        speedLimit = s.speedLimit
        rpmHigh = s.rpmHigh
        beep = s.beep
        fuelPrice = s.fuelPrice
        autoTrip = s.autoTrip
        engineOffEndDelay = s.engineOffEndDelay
        engineOffDisconnect = s.engineOffDisconnect
        autoConnect = s.autoConnect
        autoReconnect = s.autoReconnect
        autoReadDtc = s.autoReadDtc
        pollLite = s.pollLite
        mapStyle = s.mapStyle
        accelBest = s.accelBest
        brakeBestM = s.brakeBestM
        dashboardPages = s.dashboardPages
    }

    private func save() {
        let s = Snapshot(appearance: appearance, pressureUnit: pressureUnit, speedUnit: speedUnit,
                         coolantHigh: coolantHigh, voltLow: voltLow, voltHigh: voltHigh,
                         speedLimit: speedLimit, rpmHigh: rpmHigh, beep: beep,
                         fuelPrice: fuelPrice, autoTrip: autoTrip,
                         engineOffEndDelay: engineOffEndDelay,
                         engineOffDisconnect: engineOffDisconnect, autoConnect: autoConnect,
                         autoReconnect: autoReconnect, autoReadDtc: autoReadDtc, pollLite: pollLite,
                         mapStyle: mapStyle, accelBest: accelBest, brakeBestM: brakeBestM,
                         dashboardPages: dashboardPages, darkMode: nil, homeWidgets: nil)
        if let d = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(d, forKey: SettingsStore.key)
        }
    }
}
