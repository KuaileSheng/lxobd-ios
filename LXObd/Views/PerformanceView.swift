import SwiftUI

/// 性能测试：0-100 km/h 加速 + 100-0 km/h 刹车距离
struct PerformanceView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var vSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    speedHeader
                    if vSize == .compact {
                        HStack(alignment: .top, spacing: 10) {
                            accelCard
                            brakeCard
                        }
                    } else {
                        accelCard
                        brakeCard
                    }
                    noteCard
                }
                .padding(10)
            }
            .navigationTitle("性能测试")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }

    private var speedHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Metrics.speedText(obd.live, settings))
                .font(DS.num(54))
                .monospacedDigit()
                .foregroundColor(DS.metricColor(for: "speed"))
            Text(settings.speedUnit)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.secondary)
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(obd.live.connected ? DS.accent : Color.orange).frame(width: 7, height: 7)
                Text(obd.live.connected ? "OBD 已连接" : "未连接")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.card)
    }

    private var accelCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("0-100 km/h 加速")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Image(systemName: "speedometer").foregroundColor(DS.metricColor(for: "speed"))
            }
            Text(accelStatus)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                resultBox("最佳", obd.live.accelBest > 0 ? String(format: "%.2f s", obd.live.accelBest) : "—")
                resultBox("上次", obd.live.accelTime > 0 ? String(format: "%.2f s", obd.live.accelTime) : "—")
            }
            Button {
                obd.toggleAccel()
            } label: {
                Text(obd.live.accelArmed ? "取消测试" : "开始 0-100")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .glassButton(prominent: !obd.live.accelArmed)
            .tint(obd.live.accelArmed ? Color.red : DS.accent)
            .disabled(!obd.live.connected)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.card)
    }

    private var brakeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("100-0 km/h 刹车距离")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Image(systemName: "exclamationmark.octagon").foregroundColor(.orange)
            }
            Text(brakeStatus)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                resultBox("最佳", obd.live.brakeBestM > 0 ? String(format: "%.1f m", obd.live.brakeBestM) : "—")
                resultBox("上次", obd.live.brakeTime > 0 ? String(format: "%.1f m", obd.live.brakeDistM) : "—")
            }
            Button {
                obd.toggleBrake()
            } label: {
                Text(obd.live.brakeArmed ? "取消测试" : "开始 100-0 刹车")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .glassButton(prominent: !obd.live.brakeArmed)
            .tint(obd.live.brakeArmed ? Color.red : DS.accent)
            .disabled(!obd.live.connected)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.card)
    }

    private func resultBox(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11)).foregroundColor(.secondary)
            Text(value).font(DS.num(20)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .glassCard(cornerRadius: 18)
    }

    private var noteCard: some View {
        Text("安全提示：请在封闭道路或安全条件下测试，遵守交通法规。数据来自 OBD 车速（轮询周期约 0.1–0.3 秒），成绩受车辆负载、路面与轮胎影响。")
            .font(.system(size: 11.5))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .glassCard(cornerRadius: 18)
    }

    private var accelStatus: String {
        if !obd.live.connected { return "请先连接 OBD 适配器" }
        if obd.live.accelArmed {
            if obd.live.accelRunning {
                return String(format: "计时中 %.2f s，保持全油门！", obd.live.accelElapsed)
            }
            if obd.live.speedKmh > 2 { return "请先停稳车辆，再起步开始计时" }
            return "准备就绪：从静止全油门起步，到 100 km/h 自动停止"
        }
        return "点击开始 → 静止起步 → 全油门加速至 100 km/h"
    }

    private var brakeStatus: String {
        let l = obd.live
        if !l.connected { return "请先连接 OBD 适配器" }
        if l.brakeArmed {
            switch l.brakePhase {
            case 1: return "请先加速到 100 km/h 以上"
            case 2: return "已就绪！全力踩下刹车"
            case 3: return String(format: "制动中 %.1f m · %.2f s", l.brakeDistM, l.brakeTime)
            default: return "准备中…"
            }
        }
        if l.brakeTime > 0 { return String(format: "上次 %.1f m · %.2f s", l.brakeDistM, l.brakeTime) }
        return "点击开始 → 加速到 100 km/h 以上 → 全力刹车到停"
    }
}
