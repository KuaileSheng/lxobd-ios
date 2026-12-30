import SwiftUI

struct RootView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var location: LocationManager
    @State private var showSettings = false
    @State private var tab = 0

    var body: some View {
        ZStack {
            AppBackground()
            TabView(selection: $tab) {
                DashboardView(showSettings: $showSettings)
                    .tabItem { Label("仪表", systemImage: "gauge") }
                    .tag(0)
                TripView(showSettings: $showSettings)
                    .tabItem { Label("行程", systemImage: "map") }
                    .tag(1)
                FuelView(showSettings: $showSettings)
                    .tabItem { Label("油耗", systemImage: "fuelpump") }
                    .tag(2)
                DataView(showSettings: $showSettings)
                    .tabItem { Label("数据", systemImage: "list.bullet") }
                    .tag(3)
                DiagView(showSettings: $showSettings)
                    .tabItem { Label("诊断", systemImage: "stethoscope") }
                    .tag(4)
            }
            .tint(DS.accent)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .task {
            location.requestPermission()
            obd.resumeAfterLaunch()
            if settings.autoConnect {
                try? await Task.sleep(nanoseconds: 500_000_000)
                obd.connect()
            }
        }
    }
}
