import SwiftUI
import Charts

/// 电压与充电健康
struct VoltageHistoryView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss

    private var recent: [VoltageSample] { Array(obd.voltageHistory.suffix(300)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("当前电压").font(.caption).foregroundColor(.secondary)
                        Text(obd.currentVoltageText())
                            .font(DS.num(40))
                            .monospacedDigit()
                            .foregroundColor(DS.metricColor(for: "voltage"))
                        Text(obd.voltageHealthText())
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .glassCard(cornerRadius: DS.Radius.card)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("电压历史（最近 300 个采样）").font(.system(size: 15, weight: .bold))
                        if recent.count < 2 {
                            Text("采样不足：连接 OBD 后每 10 秒记录一次电压")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                                .padding(.vertical, 16)
                        } else {
                            Chart(recent) { s in
                                LineMark(x: .value("时间", s.date), y: .value("电压", s.voltage))
                                    .foregroundStyle(DS.metricColor(for: "voltage"))
                                RuleMark(y: .value("参考下限", 12.0))
                                    .foregroundStyle(.orange.opacity(0.5))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            }
                            .chartYScale(domain: 10...16)
                            .frame(height: 200)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: DS.Radius.card)

                    Text("参考范围：发动机运行 13.5–14.8V 正常；熄火静态 12.4–12.8V 正常；<12.0V 偏低（启动困难风险）；>15V 过充。数据仅作参考，不替代专业检测。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 18)

                    Button("清除电压历史", role: .destructive) {
                        obd.clearVoltageHistory()
                        toast.show("已清除电压历史")
                    }
                    .glassButton()
                    .frame(maxWidth: .infinity)
                }
                .padding(10)
            }
            .navigationTitle("电压与充电健康")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}
