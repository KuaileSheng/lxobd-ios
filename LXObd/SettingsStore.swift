import Foundation
import SwiftUI

/// 设置（UserDefaults 持久化；兼容 v1.1 / v1.2 旧存档自动迁移）
final class SettingsStore: ObservableObject {
    @Published var appearance: String = "dark" { didSet { save() } }   // dark / light / system
    @Published var nightDimMode: String = "off" { didSet { save() } }  // off / on / auto
    @Published var cockpitAuto: Bool = true { didSet { save() } }
    @Published var cockpitHideTabBar: Bool = true { didSet { save() } }
    @Published var pressureUnit: String = "kPa" { didSet { save() } }
    @Published var speedUnit: String = "km/h" { didSet { save() } }
    @Published var coolantHigh: Double = 105 { didSet { save() } }
    @Published var voltLow: Double = 12.0 { didSet { save() } }
    @Published var voltHigh: Double = 15.0 { didSet { save() } }
    @Published var speedLimit: Int = 120 { didSet { save() } }
    @Published var rpmHigh: Int = 6000 { didSet { save() } }
    @Published var beep: Bool = true { didSet { save() } }
    @Published var fuelPrice: Double = 7.85 { didSet { save() } }
    @Published var fuelPriceAuto: Bool = true { didSet { save() } }
    @Published var autoTrip: Bool = true { didSet { save() } }
    @Published var engineOffEndDelay: Double = 180 { didSet { save() } }
    @Published var engineOffDisconnect: Bool = true { didSet { save() } }
    @Published var engineOffVoltage: Double = 13.0 { didSet { save() } }
    @Published var engineOnVoltage: Double = 13.3 { didSet { save() } }
    @Published var autoConnect: Bool = true { didSet { save() } }
    @Published var autoReconnect: Bool = true { didSet { save() } }
    @Published var autoReadDtc: Bool = true { didSet { save() } }
    @Published var pollLite: Bool = false { didSet { save() } }
    @Published var mapStyle: String = "standard" { didSet { save() } }
    @Published var accelBest: Double = 0 { didSet { save() } }
    @Published var brakeBestBySpeed: [String: Double] = [:] { didSet { save() } }
    @Published var brakeStartSpeed: Int = 100 { didSet { save() } }
    @Published var brakeSafetyAck: Bool = false { didSet { save() } }
    @Published var onboardingDone: Bool = false { didSet { save() } }
    @Published var dashboardPages: [DashboardPage] = WidgetCatalog.defaultPages { didSet { save() } }
    @Published var customPids: [CustomPid] = [] { didSet { save() } }

    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    /// 当前起始速度对应的刹车最佳成绩
    func brakeBest(for speed: Int) -> Double? {
        brakeBestBySpeed[String(speed)]
    }

    private struct Snapshot: Codable {
        var appearance: String
        var nightDimMode: String
        var cockpitAuto: Bool
        var cockpitHideTabBar: Bool
        var pressureUnit: String
        var speedUnit: String
        var coolantHigh: Double
        var voltLow: Double
        var voltHigh: Double
        var speedLimit: Int
        var rpmHigh: Int
        var beep: Bool
        var fuelPrice: Double
        var fuelPriceAuto: Bool
        var autoTrip: Bool
        var engineOffEndDelay: Double
        var engineOffDisconnect: Bool
        var engineOffVoltage: Double
        var engineOnVoltage: Double
        var autoConnect: Bool
        var autoReconnect: Bool
        var autoReadDtc: Bool
        var pollLite: Bool
        var mapStyle: String
        var accelBest: Double
        var brakeBestBySpeed: [String: Double]
        var brakeStartSpeed: Int
        var brakeSafetyAck: Bool
        var onboardingDone: Bool
        var dashboardPages: [DashboardPage]
        var customPids: [CustomPid]
        // 旧版字段（只用于读取迁移）
        var darkMode: Bool?
        var homeWidgets: [HomeWidget]?
        var brakeBestM: Double?

        enum CodingKeys: String, CodingKey {
            case appearance, nightDimMode, cockpitAuto, cockpitHideTabBar
            case pressureUnit, speedUnit, coolantHigh, voltLow, voltHigh
            case speedLimit, rpmHigh, beep, fuelPrice, fuelPriceAuto, autoTrip
            case engineOffEndDelay, engineOffDisconnect, engineOffVoltage, engineOnVoltage
            case autoConnect, autoReconnect, autoReadDtc, pollLite, mapStyle
            case accelBest, brakeBestBySpeed, brakeStartSpeed, brakeSafetyAck, onboardingDone
            case dashboardPages, customPids
            case darkMode, homeWidgets, brakeBestM
        }

        init(appearance: String, nightDimMode: String, cockpitAuto: Bool, cockpitHideTabBar: Bool,
             pressureUnit: String, speedUnit: String, coolantHigh: Double, voltLow: Double, voltHigh: Double,
             speedLimit: Int, rpmHigh: Int, beep: Bool, fuelPrice: Double, fuelPriceAuto: Bool,
             autoTrip: Bool, engineOffEndDelay: Double, engineOffDisconnect: Bool,
             engineOffVoltage: Double, engineOnVoltage: Double, autoConnect: Bool, autoReconnect: Bool,
             autoReadDtc: Bool, pollLite: Bool, mapStyle: String, accelBest: Double,
             brakeBestBySpeed: [String: Double], brakeStartSpeed: Int, brakeSafetyAck: Bool,
             onboardingDone: Bool, dashboardPages: [DashboardPage], customPids: [CustomPid],
             darkMode: Bool?, homeWidgets: [HomeWidget]?, brakeBestM: Double?) {
            self.appearance = appearance
            self.nightDimMode = nightDimMode
            self.cockpitAuto = cockpitAuto
            self.cockpitHideTabBar = cockpitHideTabBar
            self.pressureUnit = pressureUnit
            self.speedUnit = speedUnit
            self.coolantHigh = coolantHigh
            self.voltLow = voltLow
            self.voltHigh = voltHigh
            self.speedLimit = speedLimit
            self.rpmHigh = rpmHigh
            self.beep = beep
            self.fuelPrice = fuelPrice
            self.fuelPriceAuto = fuelPriceAuto
            self.autoTrip = autoTrip
            self.engineOffEndDelay = engineOffEndDelay
            self.engineOffDisconnect = engineOffDisconnect
            self.engineOffVoltage = engineOffVoltage
            self.engineOnVoltage = engineOnVoltage
            self.autoConnect = autoConnect
            self.autoReconnect = autoReconnect
            self.autoReadDtc = autoReadDtc
            self.pollLite = pollLite
            self.mapStyle = mapStyle
            self.accelBest = accelBest
            self.brakeBestBySpeed = brakeBestBySpeed
            self.brakeStartSpeed = brakeStartSpeed
            self.brakeSafetyAck = brakeSafetyAck
            self.onboardingDone = onboardingDone
            self.dashboardPages = dashboardPages
            self.customPids = customPids
            self.darkMode = darkMode
            self.homeWidgets = homeWidgets
            self.brakeBestM = brakeBestM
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
            nightDimMode = try c.decodeIfPresent(String.self, forKey: .nightDimMode) ?? "off"
            cockpitAuto = try c.decodeIfPresent(Bool.self, forKey: .cockpitAuto) ?? true
            cockpitHideTabBar = try c.decodeIfPresent(Bool.self, forKey: .cockpitHideTabBar) ?? true
            pressureUnit = try c.decodeIfPresent(String.self, forKey: .pressureUnit) ?? "kPa"
            speedUnit = try c.decodeIfPresent(String.self, forKey: .speedUnit) ?? "km/h"
            coolantHigh = try c.decodeIfPresent(Double.self, forKey: .coolantHigh) ?? 105
            voltLow = try c.decodeIfPresent(Double.self, forKey: .voltLow) ?? 12.0
            voltHigh = try c.decodeIfPresent(Double.self, forKey: .voltHigh) ?? 15.0
            speedLimit = try c.decodeIfPresent(Int.self, forKey: .speedLimit) ?? 120
            rpmHigh = try c.decodeIfPresent(Int.self, forKey: .rpmHigh) ?? 6000
            beep = try c.decodeIfPresent(Bool.self, forKey: .beep) ?? true
            fuelPrice = try c.decodeIfPresent(Double.self, forKey: .fuelPrice) ?? 7.85
            fuelPriceAuto = try c.decodeIfPresent(Bool.self, forKey: .fuelPriceAuto) ?? true
            autoTrip = try c.decodeIfPresent(Bool.self, forKey: .autoTrip) ?? true
            engineOffEndDelay = try c.decodeIfPresent(Double.self, forKey: .engineOffEndDelay) ?? 180
            engineOffDisconnect = try c.decodeIfPresent(Bool.self, forKey: .engineOffDisconnect) ?? true
            engineOffVoltage = try c.decodeIfPresent(Double.self, forKey: .engineOffVoltage) ?? 13.0
            engineOnVoltage = try c.decodeIfPresent(Double.self, forKey: .engineOnVoltage) ?? 13.3
            autoConnect = try c.decodeIfPresent(Bool.self, forKey: .autoConnect) ?? true
            autoReconnect = try c.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? true
            autoReadDtc = try c.decodeIfPresent(Bool.self, forKey: .autoReadDtc) ?? true
            pollLite = try c.decodeIfPresent(Bool.self, forKey: .pollLite) ?? false
            mapStyle = try c.decodeIfPresent(String.self, forKey: .mapStyle) ?? "standard"
            accelBest = try c.decodeIfPresent(Double.self, forKey: .accelBest) ?? 0
            var best = try c.decodeIfPresent([String: Double].self, forKey: .brakeBestBySpeed) ?? [:]
            if best.isEmpty, let legacy = try c.decodeIfPresent(Double.self, forKey: .brakeBestM), legacy > 0 {
                best["100"] = legacy
            }
            brakeBestBySpeed = best
            brakeStartSpeed = try c.decodeIfPresent(Int.self, forKey: .brakeStartSpeed) ?? 100
            brakeSafetyAck = try c.decodeIfPresent(Bool.self, forKey: .brakeSafetyAck) ?? false
            onboardingDone = try c.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? false
            customPids = try c.decodeIfPresent([CustomPid].self, forKey: .customPids) ?? []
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
            brakeBestM = try c.decodeIfPresent(Double.self, forKey: .brakeBestM)
        }
    }

    private static let key = "lxobd.settings.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: SettingsStore.key),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        appearance = s.appearance
        nightDimMode = s.nightDimMode
        cockpitAuto = s.cockpitAuto
        cockpitHideTabBar = s.cockpitHideTabBar
        pressureUnit = s.pressureUnit
        speedUnit = s.speedUnit
        coolantHigh = s.coolantHigh
        voltLow = s.voltLow
        voltHigh = s.voltHigh
        speedLimit = s.speedLimit
        rpmHigh = s.rpmHigh
        beep = s.beep
        fuelPrice = s.fuelPrice
        fuelPriceAuto = s.fuelPriceAuto
        autoTrip = s.autoTrip
        engineOffEndDelay = s.engineOffEndDelay
        engineOffDisconnect = s.engineOffDisconnect
        engineOffVoltage = s.engineOffVoltage
        engineOnVoltage = s.engineOnVoltage
        autoConnect = s.autoConnect
        autoReconnect = s.autoReconnect
        autoReadDtc = s.autoReadDtc
        pollLite = s.pollLite
        mapStyle = s.mapStyle
        accelBest = s.accelBest
        brakeBestBySpeed = s.brakeBestBySpeed
        brakeStartSpeed = s.brakeStartSpeed
        brakeSafetyAck = s.brakeSafetyAck
        onboardingDone = s.onboardingDone
        dashboardPages = s.dashboardPages
        customPids = s.customPids
    }

    func save() {
        let s = Snapshot(appearance: appearance, nightDimMode: nightDimMode,
                         cockpitAuto: cockpitAuto, cockpitHideTabBar: cockpitHideTabBar,
                         pressureUnit: pressureUnit, speedUnit: speedUnit,
                         coolantHigh: coolantHigh, voltLow: voltLow, voltHigh: voltHigh,
                         speedLimit: speedLimit, rpmHigh: rpmHigh, beep: beep,
                         fuelPrice: fuelPrice, fuelPriceAuto: fuelPriceAuto,
                         autoTrip: autoTrip, engineOffEndDelay: engineOffEndDelay,
                         engineOffDisconnect: engineOffDisconnect,
                         engineOffVoltage: engineOffVoltage, engineOnVoltage: engineOnVoltage,
                         autoConnect: autoConnect, autoReconnect: autoReconnect,
                         autoReadDtc: autoReadDtc, pollLite: pollLite, mapStyle: mapStyle,
                         accelBest: accelBest, brakeBestBySpeed: brakeBestBySpeed,
                         brakeStartSpeed: brakeStartSpeed, brakeSafetyAck: brakeSafetyAck,
                         onboardingDone: onboardingDone, dashboardPages: dashboardPages,
                         customPids: customPids, darkMode: nil, homeWidgets: nil, brakeBestM: nil)
        if let d = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(d, forKey: SettingsStore.key)
        }
    }
}
