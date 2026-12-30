import SwiftUI

/// 连接页：状态 + 附近 BLE 设备列表 + 手动连接
struct ConnectionSheet: View {
    @EnvironmentObject var obd: ObdStore
    @Environment(\.dismiss) private var dismiss
    @State private var showWizard = false

    var body: some View {
        NavigationStack {
            List {
                Section("连接状态") {
                    row("状态", obd.live.status)
                    row("设备", obd.live.device)
                    row("协议", obd.live.protocolName.isEmpty ? "—" : obd.live.protocolName)
                    row("电压", Metrics.voltText(obd.live) + " V")
                    row("轮询周期", obd.live.cycleMs > 0 ? "\(obd.live.cycleMs) ms" : "—")
                    row("已探测 PID", "\(obd.live.pidCount)")
                    if obd.ble.bluetoothState != .poweredOn && !obd.live.connected {
                        Text("蓝牙状态：" + btText)
                            .font(.footnote)
                            .foregroundColor(.orange)
                    }
                    Button {
                        showWizard = true
                    } label: {
                        Label("打开连接向导", systemImage: "questionmark.circle")
                    }
                }

                if !obd.live.connected {
                    Section("附近的 OBD 适配器") {
                        if obd.ble.devices.isEmpty {
                            HStack(spacing: 8) {
                                if obd.ble.isScanning {
                                    ProgressView()
                                    Text("正在扫描…").foregroundColor(.secondary)
                                } else {
                                    Text("未发现设备").foregroundColor(.secondary)
                                }
                            }
                        } else {
                            ForEach(obd.ble.devices) { d in
                                Button {
                                    obd.connect(to: d)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "bolt.horizontal.circle.fill")
                                            .foregroundColor(DS.accent)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(d.name).foregroundColor(.primary)
                                            Text("信号 \(d.rssi) dBm")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        if obd.live.connecting {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                }
                                .disabled(obd.live.connecting)
                            }
                        }
                    }

                    Section {
                        if obd.ble.isScanning {
                            Button("停止扫描") { obd.stopScanDevices() }
                        } else {
                            Button("重新扫描") { obd.scanDevices() }
                        }
                    } footer: {
                        Text("若找不到设备：确认 iCar Pro 2S 已插紧、车辆点火或通电（OBD 口供电）、手机蓝牙已打开并允许本 App 使用蓝牙。")
                    }
                } else {
                    Section {
                        Button("断开连接", role: .destructive) {
                            obd.disconnect()
                            dismiss()
                        }
                    } footer: {
                        Text("手动断开时会自动保存当前行程。")
                    }
                }
            }
            .navigationTitle("连接 OBD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .onAppear {
                if !obd.live.connected && !obd.live.connecting && obd.ble.devices.isEmpty {
                    obd.scanDevices()
                }
            }
            .onDisappear {
                if obd.ble.isScanning { obd.stopScanDevices() }
            }
            .onChange(of: obd.live.connected) { connected in
                if connected { dismiss() }
            }
            .sheet(isPresented: $showWizard) { ConnectionWizardView() }
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k)
            Spacer()
            Text(v)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var btText: String {
        switch obd.ble.bluetoothState {
        case .poweredOff: return "蓝牙已关闭"
        case .unauthorized: return "未授权使用蓝牙"
        case .unsupported: return "设备不支持蓝牙"
        case .unknown: return "初始化中"
        case .resetting: return "重置中"
        case .poweredOn: return "已开启"
        @unknown default: return "未知"
        }
    }
}
