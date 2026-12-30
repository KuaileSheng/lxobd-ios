import WidgetKit
import SwiftUI

struct TripEntry: TimelineEntry {
    let date: Date
    let state: WidgetState
}

struct TripProvider: TimelineProvider {
    func placeholder(in context: Context) -> TripEntry {
        TripEntry(date: Date(), state: WidgetState(
            connected: true, tripPhase: "recording", tripKm: 12.3, tripSeconds: 1180, avgL100: 7.8, voltage: 14.1,
            lastTrip: WidgetTripSummary(name: "示例行程", start: Date(), km: 12.3, dur: 1180, avgL100: 7.8, score: 92),
            monthKm: 320, monthCost: 210, monthAvgL100: 7.9, fuelPrice: 7.85))
    }

    func getSnapshot(in context: Context, completion: @escaping (TripEntry) -> Void) {
        let st = WidgetSharedStore.load() ?? placeholder(in: context).state
        completion(TripEntry(date: Date(), state: st))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TripEntry>) -> Void) {
        let now = Date()
        let st = WidgetSharedStore.load() ?? WidgetState()
        let entry = TripEntry(date: now, state: st)
        let next = now.addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct TripWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LXObdTripWidget", provider: TripProvider()) { entry in
            TripWidgetView(entry: entry)
        }
        .configurationDisplayName("LX OBD 行程")
        .description("本次行程、最近油耗与电压（支持主屏 / 锁屏 / StandBy / CarPlay）")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

extension View {
    @ViewBuilder
    func lxWidgetBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.03, green: 0.06, blue: 0.10),
                                        Color(red: 0.05, green: 0.12, blue: 0.16)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        } else {
            self.background(LinearGradient(colors: [Color(red: 0.03, green: 0.06, blue: 0.10),
                                                    Color(red: 0.05, green: 0.12, blue: 0.16)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}

struct TripWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TripEntry

    private var st: WidgetState { entry.state }
    private var active: Bool { st.tripPhase == "recording" || st.tripPhase == "engineOffPending" }

    private var statusText: String {
        switch st.tripPhase {
        case "recording": return "记录中"
        case "engineOffPending": return "已熄火 · 等待结束"
        default: return st.connected ? "待命" : "未连接"
        }
    }

    private var primaryValue: String {
        if active { return String(format: "%.1f", st.tripKm) }
        if let t = st.lastTrip { return String(format: "%.1f", t.km) }
        return "—"
    }

    private var primaryLabel: String {
        if active { return "本次里程 km" }
        if st.lastTrip != nil { return "最近行程 km" }
        return "连接 OBD 记录行程"
    }

    var body: some View {
        switch family {
        case .systemMedium:
            mediumView
        case .accessoryCircular:
            circularView
        case .accessoryRectangular:
            rectangularView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(active ? Color.green : Color.white.opacity(0.5)).frame(width: 8, height: 8)
                Text(statusText).font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Text(primaryValue)
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(primaryLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .lineLimit(1)
            Spacer(minLength: 0)
            HStack {
                Text(st.voltage > 0 ? String(format: "%.1f V", st.voltage) : "—")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                Spacer()
                if active {
                    Text(String(format: "%.0f L/100km", st.avgL100 > 0 ? st.avgL100 : 0))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.35, green: 0.95, blue: 0.62))
                        .lineLimit(1)
                } else if let t = st.lastTrip {
                    Text(String(format: "%.1f L/100km", t.avgL100))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.35, green: 0.95, blue: 0.62))
                        .lineLimit(1)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .lxWidgetBackground()
    }

    private var mediumView: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("最近行程").font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.6))
                Text(st.lastTrip?.name ?? "暂无记录").font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                Spacer(minLength: 0)
                if let t = st.lastTrip {
                    Text(String(format: "%.1f km", t.km))
                        .font(.system(size: 26, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(.white)
                    Text(String(format: "%.1f L/100km · 评分 %d", t.avgL100, t.score))
                        .font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
                } else {
                    Text("驾驶后自动生成").font(.system(size: 12)).foregroundColor(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text("本月").font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.6))
                Spacer(minLength: 0)
                Text(String(format: "%.0f km", st.monthKm))
                    .font(.system(size: 26, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(.white)
                Text(String(format: "¥%.0f · %.1f L/100km", st.monthCost, st.monthAvgL100))
                    .font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
                HStack(spacing: 4) {
                    Circle().fill(active ? Color.green : Color.white.opacity(0.5)).frame(width: 7, height: 7)
                    Text(statusText).font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .lxWidgetBackground()
    }

    private var circularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(primaryValue)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("km")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Circle().fill(active ? Color.green : Color.secondary).frame(width: 6, height: 6)
                Text(statusText).font(.caption2).foregroundColor(.secondary).lineLimit(1)
            }
            Text(primaryValue + " km")
                .font(.headline)
                .monospacedDigit()
            if let t = st.lastTrip {
                Text(String(format: "%.1f L/100km · 评分 %d", t.avgL100, t.score))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                Text("LX OBD").font(.caption2).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
