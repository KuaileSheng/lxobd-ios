import SwiftUI

@main
struct LXObdApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var trips: TripStore
    @StateObject private var location: LocationManager
    @StateObject private var obd: ObdStore
    @StateObject private var toast: ToastCenter

    init() {
        let s = SettingsStore()
        let t = TripStore()
        let l = LocationManager()
        // 油价默认跟随最近一次加油记录
        if s.fuelPriceAuto, let p = t.latestFuelPrice {
            s.fuelPrice = p
        }
        _settings = StateObject(wrappedValue: s)
        _trips = StateObject(wrappedValue: t)
        _location = StateObject(wrappedValue: l)
        _obd = StateObject(wrappedValue: ObdStore(settings: s, trips: t, location: l))
        _toast = StateObject(wrappedValue: ToastCenter())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(trips)
                .environmentObject(location)
                .environmentObject(obd)
                .environmentObject(toast)
                .preferredColorScheme(settings.colorScheme)
        }
    }
}
