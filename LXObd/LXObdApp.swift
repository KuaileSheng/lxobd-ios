import SwiftUI

@main
struct LXObdApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var trips: TripStore
    @StateObject private var location: LocationManager
    @StateObject private var obd: ObdStore

    init() {
        let s = SettingsStore()
        let t = TripStore()
        let l = LocationManager()
        _settings = StateObject(wrappedValue: s)
        _trips = StateObject(wrappedValue: t)
        _location = StateObject(wrappedValue: l)
        _obd = StateObject(wrappedValue: ObdStore(settings: s, trips: t, location: l))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(trips)
                .environmentObject(location)
                .environmentObject(obd)
                .preferredColorScheme(settings.darkMode ? .dark : .light)
        }
    }
}
