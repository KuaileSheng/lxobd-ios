import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("外观") {
                    Picker("外观模式", selection: $settings.appearance) {
                        Text("深色").tag("dark")
                        Text("浅色").tag("light")
                        Text("跟随系统").tag("system")
                    }
                    Picker("夜间调光", selection: $settings.nightDimMode) {
                        Text("关闭").tag("off")
                        Text("开启").tag("on")
                        Text("自动（19:00–6:00）").tag("auto")
                    }
                    Toggle("横屏自动进入驾驶舱", isOn: $settings.cockpitAuto)
                    Toggle("驾驶舱隐藏标签栏", isOn: $settings.cockpitHideTabBar)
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
                Section("行程与自动记录") {
                    Toggle("自动记录行程（点火开始 / 熄火保存）", isOn: $settings.autoTrip)
                    Picker("熄火后自动结束", selection: $settings.engineOffEndDelay) {
                        Text("30 秒").tag(30.0)
                        Text("1 分钟").tag(60.0)
                        Text("3 分钟").tag(180.0)
                        Text("5 分钟").tag(300.0)
                    }
                    Toggle("熄火自动断开（5 分钟）", isOn: $settings.engineOffDisconnect)
                    Toggle("断线自动重连（自动接续当前行程）", isOn: $settings.autoReconnect)
                    fuelPriceSection
                    VStack(alignment: .leading, spacing: 4) {
                        Stepper(value: $settings.engineOffVoltage, in: 12.4...13.6, step: 0.1) {
                            Text("熄火判定电压 " + String(format: "%.1f", settings.engineOffVoltage) + " V")
                        }
                        Stepper(value: $settings.engineOnVoltage, in: 13.0...14.5, step: 0.1) {
                            Text("点火判定电压 " + String(format: "%.1f", settings.engineOnVoltage) + " V")
                        }
                        Text("若车辆启停/智能充电导致熄火或点火误判，可微调这两个阈值。")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    Text("停车（发动机仍运转）不会结束行程；熄火后等待上面设定的时间自动结束保存；BLE 意外断开自动重连并继续同一行程，重连失败（约 90 秒）则自动保存。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Section("连接与轮询") {
                    Toggle("打开 App 自动连接", isOn: $settings.autoConnect)
                    Toggle("连接后自动读故障码", isOn: $settings.autoReadDtc)
                    Toggle("精简轮询（6 项，更省流量）", isOn: $settings.pollLite)
                    Picker("地图样式", selection: $settings.mapStyle) {
                        Text("标准").tag("standard")
                        Text("混合卫星").tag("hybrid")
                    }
                }
                Section("报警与性能") {
                    NavigationLink {
                        AlarmSettingsView()
                    } label: {
                        Label("报警阈值", systemImage: "bell.badge")
                    }
                    NavigationLink {
                        PerformanceSettingsView()
                    } label: {
                        Label("性能测试记录", systemImage: "stopwatch")
                    }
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
                    LabeledContent("版本", value: "1.3.0 (iOS)")
                    LabeledContent("包名", value: "com.lx04.obd")
                    LabeledContent("设备", value: obd.live.device)
                    LabeledContent("协议", value: obd.live.protocolName.isEmpty ? "—" : obd.live.protocolName)
                    LabeledContent("已探测 PID", value: "\(obd.live.pidCount)")
                    Text("BLE 直连 OBD 适配器（iCar Pro 2S），地图使用系统 MapKit；支持横屏驾驶舱与 HUD 镜像。")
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

    @ViewBuilder
    private var fuelPriceSection: some View {
        let latest = trips.latestFuel
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("当前油价")
                Spacer()
                Text(String(format: "¥%.2f / L", settings.fuelPrice))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(settings.fuelPriceAuto ? DS.accent : .primary)
            }
            Text(settings.fuelPriceAuto
                 ? (latest != nil ? "来自最近一次加油（\(Metrics.mmdd(latest!.date))）" : "暂无加油记录，使用手动值")
                 : "手动设置")
                .font(.caption)
                .foregroundColor(.secondary)
            Toggle("跟随最后一次加油记录", isOn: Binding(get: { settings.fuelPriceAuto }, set: { newVal in
                if newVal {
                    settings.fuelPriceAuto = true
                    trips.syncFuelPrice(settings: settings)
                } else {
                    if let p = trips.latestFuelPrice { settings.fuelPrice = p }
                    settings.fuelPriceAuto = false
                }
            }))
            if !settings.fuelPriceAuto || trips.latestFuelPrice == nil {
                Stepper(value: $settings.fuelPrice, in: 5...12, step: 0.01) {
                    Text(String(format: "手动油价 ¥%.2f / L", settings.fuelPrice))
                }
            }
            if !settings.fuelPriceAuto && trips.latestFuelPrice != nil {
                Button("恢复跟随上次加油") {
                    settings.fuelPriceAuto = true
                    trips.syncFuelPrice(settings: settings)
                    toast.show("已恢复跟随上次加油价格")
                }
            }
            Text("加油记录有新价格时自动更新；关闭后可手动指定。")
                .font(.footnote)
                .foregroundColor(.secondary)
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

struct AlarmSettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    private let speedLimits = [60, 80, 100, 120, 140, 160, 180, 200]
    private let rpmHighs = [4000, 5000, 5500, 6000, 6500, 7000, 7500, 8000]

    var body: some View {
        Form {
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
                Toggle("报警蜂鸣（声音 + 振动）", isOn: $settings.beep)
            }
            Section {
                Text("触发条件持续 2 秒后报警；报警期间仪表盘顶部显示红色横幅。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("报警阈值")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PerformanceSettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter

    private var speeds: [Int] {
        settings.brakeBestBySpeed.keys.compactMap { Int($0) }.sorted(by: >)
    }

    var body: some View {
        Form {
            Section("刹车测试") {
                Stepper(value: $settings.brakeStartSpeed, in: 20...200, step: 5) {
                    Text("默认起始速度 \(settings.brakeStartSpeed) km/h")
                }
                HStack(spacing: 8) {
                    ForEach([60, 80, 100, 120], id: \.self) { v in
                        Button("\(v)") { settings.brakeStartSpeed = v }
                            .buttonStyle(.bordered)
                            .tint(settings.brakeStartSpeed == v ? DS.accent : .secondary)
                    }
                }
                Text("刹车测试会按该速度作为起始速度（如 80-0、100-0、120-0），最佳成绩按速度分别保存。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            Section("最佳成绩") {
                LabeledContent("0-100 km/h", value: obd.live.accelBest > 0 ? String(format: "%.2f s", obd.live.accelBest) : "—")
                if speeds.isEmpty {
                    Text("暂无刹车测试成绩").foregroundColor(.secondary)
                } else {
                    ForEach(speeds, id: \.self) { v in
                        let best = settings.brakeBestBySpeed[String(v)] ?? 0
                        LabeledContent("\(v)-0 刹车", value: String(format: "%.1f m", best))
                    }
                }
                Button("清除最佳成绩", role: .destructive) {
                    obd.resetBest()
                    toast.show("已清除最佳成绩")
                }
            }
        }
        .navigationTitle("性能测试记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}
