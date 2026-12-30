import ActivityKit
import WidgetKit
import SwiftUI

@available(iOS 16.1, *)
struct TripLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle().fill(Color.green).frame(width: 7, height: 7)
                        Text(phaseText(context.state))
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Text(String(format: "%.1f km", context.state.km))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(String(format: "平均 %.0f L/100km", context.state.avgL100 > 0 ? context.state.avgL100 : 0))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(fmtDur(context.state.seconds))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(context.state.voltage > 0 ? String(format: "%.1f V", context.state.voltage) : "—")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(14)
            .widgetURL(URL(string: "lxobd://trip"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(phaseText(context.state)).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                        Text(String(format: "%.1f km", context.state.km))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(fmtDur(context.state.seconds))
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text(context.state.voltage > 0 ? String(format: "%.1f V", context.state.voltage) : "—")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(String(format: "平均 %.1f L/100km", context.state.avgL100 > 0 ? context.state.avgL100 : 0))
                            .font(.caption)
                        Spacer()
                        if context.state.phase == "engineOffPending" {
                            Text("已熄火 · \(context.state.engineOffRemaining)s 后结束")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text(String(format: "%.1f", context.state.km))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            } compactTrailing: {
                Text(fmtDurShort(context.state.seconds))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "car.fill").foregroundColor(.green)
            }
            .widgetURL(URL(string: "lxobd://trip"))
        }
    }

    private func phaseText(_ s: TripActivityAttributes.ContentState) -> String {
        switch s.phase {
        case "recording": return "行程记录中"
        case "engineOffPending": return "已熄火 · 等待结束"
        default: return "行程"
        }
    }

    private func fmtDur(_ s: Double) -> String {
        let sec = max(0, Int(s))
        let h = sec / 3600, m = (sec % 3600) / 60, ss = sec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, ss) : String(format: "%d:%02d", m, ss)
    }

    private func fmtDurShort(_ s: Double) -> String {
        let sec = max(0, Int(s))
        return sec >= 3600 ? String(format: "%dh%02d", sec / 3600, (sec % 3600) / 60) : String(format: "%d:%02d", sec / 60, sec % 60)
    }
}
