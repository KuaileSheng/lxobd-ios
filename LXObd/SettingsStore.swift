import Foundation

/// 设置（UserDefaults 持久化，与 Android 版 / 原型字段一一对应）
final class SettingsStore: ObservableObject {
    @Published var darkMode: Bool = true { didSet { save() } }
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
    @Published var autoConnect: Bool = true { didSet { save() } }
    @Published var autoReadDtc: Bool = true { didSet { save() } }
    @Published var pollLite: Bool = false { didSet { save() } }
    @Published var engineOffDisconnect: Bool = true { didSet { save() } }
    @Published var accelBest: Double = 0 { didSet { save() } }
    @Published var homeWidgets: [HomeWidget] = WidgetCatalog.presets[0].items { didSet { save() } }

    private struct Snapshot: Codable {
        var darkMode: Bool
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
        var autoConnect: Bool
        var autoReadDtc: Bool
        var pollLite: Bool
        var engineOffDisconnect: Bool
        var accelBest: Double
        var homeWidgets: [HomeWidget]
    }

    private static let key = "lxobd.settings.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: SettingsStore.key),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        darkMode = s.darkMode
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
        autoConnect = s.autoConnect
        autoReadDtc = s.autoReadDtc
        pollLite = s.pollLite
        engineOffDisconnect = s.engineOffDisconnect
        accelBest = s.accelBest
        if !s.homeWidgets.isEmpty { homeWidgets = s.homeWidgets }
    }

    private func save() {
        let s = Snapshot(darkMode: darkMode, pressureUnit: pressureUnit, speedUnit: speedUnit,
                         coolantHigh: coolantHigh, voltLow: voltLow, voltHigh: voltHigh,
                         speedLimit: speedLimit, rpmHigh: rpmHigh, beep: beep,
                         fuelPrice: fuelPrice, autoTrip: autoTrip, autoConnect: autoConnect,
                         autoReadDtc: autoReadDtc, pollLite: pollLite,
                         engineOffDisconnect: engineOffDisconnect, accelBest: accelBest,
                         homeWidgets: homeWidgets)
        if let d = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(d, forKey: SettingsStore.key)
        }
    }
}
