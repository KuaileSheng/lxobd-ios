import SwiftUI

/// 首次连接向导：4 步检查 + 一键扫描连接
struct ConnectionWizardView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var location: LocationManager
    @Environment(\.dismiss) private var dismiss

    private let steps: [(String, String)] = [
        ("1. 插好适配器", "把 Vgate iCar Pro 2S 插紧到 OBD 口（车辆点火或通电时 OBD 口才有电）"),
        ("2. 打开蓝牙并授权", "打开手机蓝牙，并允许 LX OBD 使用蓝牙"),
        ("3. 扫描并连接", "点击下方“扫描并连接”，App 会自动查找名称含 Vgate / iCar / VLINK 的设备"),
        ("4. 自动检测", "连接后自动执行 ATZ / ATDPN / 读 0100 / 读 VIN，显示结果")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(steps.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(DS.accent)
                                .font(.system(size: 18))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(steps[i].0).font(.system(size: 15, weight: .semibold))
                                Text(steps[i].1).font(.system(size: 13)).foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20)
                    }

                    if obd.live.connected {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("连接成功", systemImage: "checkmark.seal.fill").foregroundColor(DS.accent)
                            Text("设备：\(obd.live.device)")
                            Text("协议：\(obd.live.protocolName.isEmpty ? "—" : obd.live.protocolName) · PID \(obd.live.pidCount)")
                            if !obd.live.vin.isEmpty { Text("VIN：\(obd.live.vin)") }
                        }
                        .font(.system(size: 13))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20)
                    } else {
                        Text(obd.live.status).font(.system(size: 13)).foregroundColor(.secondary)
                    }

                    if obd.live.connected {
                        Button("完成") { dismiss() }
                            .glassButton(prominent: true)
                            .tint(DS.accent)
                            .frame(maxWidth: .infinity)
                    } else {
                        Button(obd.live.connecting ? "连接中…" : "扫描并连接") {
                            obd.connect()
                        }
                        .glassButton(prominent: true)
                        .tint(DS.accent)
                        .frame(maxWidth: .infinity)
                        .disabled(obd.live.connecting)
                    }
                }
                .padding(10)
            }
            .navigationTitle("连接向导")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
            .onAppear { location.requestPermission() }
            .onChange(of: obd.live.connected) { connected in
                if connected { obd.syncWidgetState(now: Date(), force: true, reload: true) }
            }
        }
    }
}
