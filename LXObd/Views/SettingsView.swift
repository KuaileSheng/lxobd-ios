import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var location: LocationManager
    @Environment(\.dismiss) private var dismiss

    private let speedLimits = [60, 80, 100, 120, 140, 160, 180, 200]
    private let rpmHighs = [4000, 5000, 5500, 6000, 6500, 7000, 7500, 8000]

    var body: some View {
        NavigationStack {
            Form {
                Section("外观") {
                    Toggle("深色模式", isOn: $settings.darkMode)
                }
                Section("单位") {
                    Picker("压力单位", selection: $settings.pressureUnit) {
                        Text("kPa").tag("kPa")
                        Text("bar").tag("bar")
                        Text("psi").tag("psi")
                    }
                    Picker("车速单位", selection: $settings.speedUnit) {
                        Text("km/h").tag("km/h")
                        Text("mph").tag("mph")
                    }
                }
                Section("报警阈值") {
                    Stepper(value: $settings.coolantHigh, in: 90...120, step: 5) {
                        Text("冷却液高温 \(Int(settings.coolantHigh)) °C")
                    }
                    Stepper(value: $settings.voltLow, in: 10...13.5, step: 0.5) {
                        Text("电压过低 " + String(format: "%.1f", settings.voltLow) + " V")
                    }
                    Stepper(value: $settings.voltHigh, in: 13.5...16, step: 0.5) {
                        Text("电压过高 " + String(format: "%.1f", settings.voltHigh) + " V")
                    }
                    Picker("超速（0=关）", selection: $settings.speedLimit) {
                        Text("关").tag(0)
                        ForEach(speedLimits, id: \.self) { v in
                            Text("\(v) km/h").tag(v)
                        }
                    }
                    Picker("转速过高（0=关）", selection: $settings.rpmHigh) {
                        Text("关").tag(0)
                        ForEach(rpmHighs, id: \.self) { v in
                            Text("\(v) rpm").tag(v)
                        }
                    }
                    Toggle("报警蜂鸣", isOn: $settings.beep)
                }
                Section("行程与油耗") {
                    Stepper(value: $settings.fuelPrice, in: 5...12, step: 0.1) {
                        Text("油价 " + String(format: "%.2f", settings.fuelPrice) + " 元/L")
                    }
                    Toggle("自动记录行程（点火开始 / 熄火保存）", isOn: $settings.autoTrip)
                    Toggle("熄火自动断开（5 分钟）", isOn: $settings.engineOffDisconnect)
                }
                Section("连接与轮询") {
                    Toggle("打开 App 自动连接", isOn: $settings.autoConnect)
                    Toggle("连接后自动读故障码", isOn: $settings.autoReadDtc)
                    Toggle("精简轮询（6 项，更省流量）", isOn: $settings.pollLite)
                }
                Section("定位与轨迹") {
                    HStack {
                        Text("定位权限")
                        Spacer()
                        Text(authText).foregroundColor(.secondary)
                    }
                    if location.authStatus != .authorizedAlways {
                        Button("申请“始终”定位（后台/锁屏记录轨迹）") {
                            location.requestAlways()
                        }
                    }
                    Text("iPhone 自带 GPS 记录轨迹；轨迹按速度着色（蓝 0 → 绿 30 → 黄 60 → 橙 90 → 红 120+ km/h）。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Section("关于") {
                    LabeledContent("版本", value: "1.1.0 (iOS)")
                    LabeledContent("包名", value: "com.lx04.obd")
                    LabeledContent("设备", value: obd.live.device)
                    LabeledContent("协议", value: obd.live.protocolName.isEmpty ? "—" : obd.live.protocolName)
                    LabeledContent("已探测 PID", value: "\(obd.live.pidCount)")
                    Text("BLE 直连 OBD 适配器（iCar Pro 2S），地图使用系统 MapKit；iOS 版不含悬浮窗（系统限制）。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var authText: String {
        switch location.authStatus {
        case .authorizedAlways: return "始终"
        case .authorizedWhenInUse: return "使用期间"
        case .denied: return "已拒绝"
        case .restricted: return "受限"
        case .notDetermined: return "未询问"
        @unknown default: return "未知"
        }
    }
}
