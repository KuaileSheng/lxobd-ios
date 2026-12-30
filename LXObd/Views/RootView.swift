import SwiftUI

struct RootView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var toast: ToastCenter
    @State private var showSettings = false
    @State private var tab = 0
    @State private var lastTripCount = -1
    @State private var didStart = false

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
            if isNightDim {
                Color.black.opacity(0.30)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            toastOverlay
        }
        .animation(.easeOut(duration: 0.2), value: toast.message)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: Binding(get: { !settings.onboardingDone },
                                              set: { if !$0 { settings.onboardingDone = true } })) {
            OnboardingView()
        }
        .task {
            lastTripCount = trips.trips.count
            if settings.onboardingDone { startAfterOnboarding() }
        }
        .onChange(of: settings.onboardingDone) { done in
            if done { startAfterOnboarding() }
        }
        .onChange(of: trips.trips.count) { c in
            if lastTripCount >= 0 && c > lastTripCount {
                toast.show("行程已保存")
            }
            lastTripCount = c
        }
        .onOpenURL { url in
            if url.scheme?.lowercased() == "lxobd" {
                tab = 1
            }
        }
    }

    private var isNightDim: Bool {
        switch settings.nightDimMode {
        case "on": return true
        case "auto":
            let h = Calendar.current.component(.hour, from: Date())
            return h >= 19 || h < 6
        default: return false
        }
    }

    private func startAfterOnboarding() {
        guard !didStart else { return }
        didStart = true
        location.requestPermission()
        obd.resumeAfterLaunch()
        if settings.autoConnect {
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                obd.connect()
            }
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let msg = toast.message {
            VStack {
                Text(msg)
                    .font(.system(size: 13.5, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .glassCapsule()
                    .padding(.top, 8)
                Spacer()
            }
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
        }
    }
}
