import SwiftUI

struct DiagView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Binding var showSettings: Bool
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        tile("故障码数量", obd.live.dtc.map { String($0.count) } ?? "—")
                        tile("电压 V", Metrics.voltText(obd.live))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(dtcText).font(.system(size: 15))
                        if let d = obd.live.dtc {
                            if !d.stored.isEmpty {
                                Text("存储：" + d.stored.joined(separator: ", "))
                                    .font(.system(size: 14)).foregroundColor(.red)
                            }
                            if !d.pending.isEmpty {
                                Text("待定：" + d.pending.joined(separator: ", "))
                                    .font(.system(size: 14)).foregroundColor(.orange)
                            }
                            if !d.permanent.isEmpty {
                                Text("永久：" + d.permanent.joined(separator: ", "))
                                    .font(.system(size: 14)).foregroundColor(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .glassCard(cornerRadius: 20)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        Button {
                            Task { await obd.readDtc() }
                        } label: {
                            actionLabel("读取故障码", "waveform.path.ecg")
                        }
                        .glassButton()
                        .disabled(!obd.live.connected)

                        Button {
                            showClearConfirm = true
                        } label: {
                            actionLabel("清除故障码", "trash")
                        }
                        .glassButton()
                        .disabled(!obd.live.connected)

                        Button {
                            Task { await obd.readVin() }
                        } label: {
                            actionLabel("读 VIN", "barcode")
                        }
                        .glassButton()
                        .disabled(!obd.live.connected)

                        ShareLink(item: obd.exportLogText()) {
                            actionLabel("导出日志", "square.and.arrow.up")
                        }
                        .glassButton()
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("VIN: " + (obd.live.vin.isEmpty ? "—" : obd.live.vin))
                            .font(.system(size: 13))
                        Text("设备: \(obd.live.device) · 协议: \(obd.live.protocolName.isEmpty ? "—" : obd.live.protocolName) · PID: \(obd.live.pidCount)")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                        if !obd.live.connected && !obd.live.status.isEmpty {
                            Text("状态: " + obd.live.status)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .glassCard(cornerRadius: 20)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("最近事件").font(.system(size: 13, weight: .semibold)).foregroundColor(.secondary)
                        if obd.logs.isEmpty {
                            Text("暂无事件").font(.system(size: 12)).foregroundColor(.secondary)
                        }
                        ForEach(recentLogs.indices, id: \.self) { i in
                            Text(recentLogs[i])
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .glassCard(cornerRadius: 20)
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 18)
            }
            .navigationTitle("诊断")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .alert("清除故障码", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) { }
                Button("清除", role: .destructive) {
                    Task { await obd.clearDtc() }
                }
            } message: {
                Text("将发送 OBD 模式 04 清除发动机 ECU 故障码，并重置排放监测就绪状态。请确认车辆已静止、发动机处于怠速或熄火状态。")
            }
        }
    }

    private var recentLogs: [String] {
        Array(obd.logs.prefix(12))
    }

    private var dtcText: String {
        if let d = obd.live.dtc {
            return "存储故障码（\(d.stored.count)）：" + (d.stored.isEmpty ? "无" : d.stored.joined(separator: ", "))
        }
        return "故障码：尚未读取"
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(.secondary)
            Text(value).font(.system(size: 32, weight: .bold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: 22)
    }

    private func actionLabel(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 14))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}
