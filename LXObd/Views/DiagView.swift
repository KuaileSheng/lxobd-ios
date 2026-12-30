import SwiftUI

struct DiagView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.verticalSizeClass) private var vSize
    @Binding var showSettings: Bool
    @State private var showClearConfirm = false

    private var isLandscape: Bool { vSize == .compact }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    topTiles
                    dtcCard
                    readinessCard
                    freezeCard
                    actionGrid
                    infoCard
                    logsCard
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

    // MARK: - 顶部统计

    private var topTiles: some View {
        HStack(spacing: 8) {
            tile("故障码数量", obd.live.dtc.map { String($0.count) } ?? "—")
            tile("电压 V", Metrics.voltText(obd.live))
            tile("就绪监测", readinessSummary)
        }
    }

    private var readinessSummary: String {
        guard let r = obd.live.readiness else { return "—" }
        return "\(r.items.filter { $0.ready }.count)/\(r.items.count)"
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(.secondary).lineLimit(1)
            Text(value).font(DS.num(30)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: DS.Radius.tile)
    }

    // MARK: - 故障码

    private var dtcCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("故障码").font(.system(size: 15, weight: .bold))
                Spacer()
                if let d = obd.live.dtc {
                    Text("存储 \(d.stored.count) · 待定 \(d.pending.count) · 永久 \(d.permanent.count)")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
            }
            if let d = obd.live.dtc {
                if d.stored.isEmpty && d.pending.isEmpty && d.permanent.isEmpty {
                    Text("未发现故障码 ✓").font(.system(size: 14)).foregroundColor(DS.accent)
                } else {
                    if !d.stored.isEmpty { dtcGroup("存储故障码", d.stored, color: .red) }
                    if !d.pending.isEmpty { dtcGroup("待定故障码", d.pending, color: .orange) }
                    if !d.permanent.isEmpty { dtcGroup("永久故障码", d.permanent, color: .secondary) }
                }
            } else {
                Text("尚未读取：点击下方“读取故障码”").font(.system(size: 13)).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: 20)
    }

    private func dtcGroup(_ title: String, _ codes: [String], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(color)
            ForEach(codes, id: \.self) { code in
                VStack(alignment: .leading, spacing: 1) {
                    Text(code)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundColor(color)
                    Text(DtcDescriptions.describe(code))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - 就绪状态

    private var readinessCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("就绪状态（I/M）").font(.system(size: 15, weight: .bold))
                Spacer()
                if let r = obd.live.readiness {
                    Text(r.milOn ? "故障灯 MIL：亮" : "故障灯 MIL：灭")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(r.milOn ? .orange : .secondary)
                }
            }
            if let r = obd.live.readiness {
                if r.items.isEmpty {
                    Text("车辆未上报就绪监测信息").font(.system(size: 13)).foregroundColor(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                        ForEach(r.items) { item in
                            HStack(spacing: 5) {
                                Image(systemName: item.ready ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                                    .font(.system(size: 12))
                                    .foregroundColor(item.ready ? DS.accent : .orange)
                                Text(item.name)
                                    .font(.system(size: 12.5))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            } else {
                Text("尚未读取：读取故障码时自动获取（Mode 01 PID 01）")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: 20)
    }

    // MARK: - 冻结帧

    private var freezeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("冻结帧（故障发生瞬间数据）").font(.system(size: 15, weight: .bold))
                Spacer()
                if let ff = obd.live.freezeFrame {
                    Text(ff.dtc).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundColor(.red)
                }
            }
            if let ff = obd.live.freezeFrame {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                    ForEach(freezeRows(ff).indices, id: \.self) { i in
                        let row = freezeRows(ff)[i]
                        HStack {
                            Text(row.0).font(.system(size: 12)).foregroundColor(.secondary)
                            Spacer()
                            Text(row.1).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                        }
                    }
                }
            } else {
                Text("暂无冻结帧数据（读取故障码时自动获取；无存储故障码则没有冻结帧）")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: 20)
    }

    private func freezeRows(_ ff: FreezeFrame) -> [(String, String)] {
        var rows: [(String, String)] = []
        if let v = ff.rpm { rows.append(("转速", String(format: "%.0f rpm", v))) }
        if let v = ff.speedKmh { rows.append(("车速", String(format: "%.0f km/h", v))) }
        if let v = ff.coolantC { rows.append(("水温", String(format: "%.0f °C", v))) }
        if let v = ff.loadPct { rows.append(("负荷", String(format: "%.0f %%", v))) }
        if let v = ff.throttlePct { rows.append(("节气门", String(format: "%.0f %%", v))) }
        if let v = ff.mapKpa { rows.append(("歧管压力", String(format: "%.0f kPa", v))) }
        if let v = ff.mafGs { rows.append(("空气流量", String(format: "%.1f g/s", v))) }
        return rows
    }

    // MARK: - 操作

    private var actionGrid: some View {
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
                Task { await obd.readFreezeFrame() }
            } label: {
                actionLabel("读取冻结帧", "snowflake")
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
    }

    private func actionLabel(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 14))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }

    // MARK: - 信息 / 日志

    private var infoCard: some View {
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
    }

    private var logsCard: some View {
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

    private var recentLogs: [String] {
        Array(obd.logs.prefix(12))
    }
}
