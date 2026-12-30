import SwiftUI
import Combine

struct TripView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var settings: SettingsStore
    @Binding var showSettings: Bool

    @State private var selectedTripId: UUID? = nil      // nil = 本次行程
    @State private var replayFrac: Double = 1.0
    @State private var replayPlaying = false
    @State private var fitToken = 0
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    // MARK: - 选中行程的数据

    private var selectedTrip: Trip? {
        guard let id = selectedTripId else { return nil }
        return trips.trips.first { $0.id == id }
    }
    private var points: [TripPoint] {
        if let t = selectedTrip { return t.points }
        return location.points
    }
    private var dur: Double {
        if let t = selectedTrip { return max(1, t.dur) }
        return max(1, obd.live.tripSeconds)
    }
    private var parkedNow: Bool {
        guard selectedTripId == nil else { return false }
        let l = obd.live
        return l.connected && l.voltageV > 0 && l.voltageV < 13.0 && l.rpm <= 0 && l.speedKmh <= 0
    }
    private var statKm: Double { selectedTrip?.km ?? obd.live.tripKm }
    private var statDur: Double { selectedTrip?.dur ?? obd.live.tripSeconds }
    private var statAvgL100: Double { selectedTrip.map { $0.avgL100 } ?? obd.live.avgL100 }
    private var statAvgSpeed: Double {
        if let t = selectedTrip { return t.avgSpeed }
        let l = obd.live
        return (l.tripKm > 0.05 && l.tripSeconds > 5) ? l.tripKm / (l.tripSeconds / 3600) : 0
    }
    private var statMax: Double { selectedTrip?.maxSpeed ?? obd.live.tripMaxSpeed }
    private var statScore: Int? {
        if let t = selectedTrip { return t.score }
        return obd.live.tripKm > 0.05 ? Metrics.tripScore(obd.live) : nil
    }
    private var statFuelL: Double { selectedTrip?.fuelL ?? obd.live.tripFuelL }
    private var statHarshA: Int { selectedTrip?.harshAccel ?? obd.live.harshAccel }
    private var statHarshB: Int { selectedTrip?.harshBrake ?? obd.live.harshBrake }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                mapArea
                replayBar
                ScrollView {
                    VStack(spacing: 8) {
                        statsGrid
                        extraLine
                        actionButtons
                        tripList
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
                }
            }
            .navigationTitle("行程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .onReceive(timer) { _ in
                guard replayPlaying else { return }
                replayFrac = min(1, replayFrac + 0.012)
                if replayFrac >= 1 { replayPlaying = false }
            }
            .onChange(of: selectedTripId) { _ in
                replayPlaying = false
                replayFrac = 1
                fitToken += 1
            }
        }
    }

    // MARK: - 地图

    private var mapArea: some View {
        ZStack(alignment: .topLeading) {
            TripMapView(points: points, frac: replayFrac, fitToken: fitToken,
                        dark: settings.darkMode, parked: parkedNow)
                .frame(height: 290)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.5))
            Text(badgeText)
                .font(.system(size: 12.5, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .glassCapsule()
                .padding(8)
            if points.count < 2 {
                VStack {
                    Spacer()
                    HStack {
                        Text("暂无轨迹点：连接 OBD 并允许定位后行驶会自动记录轨迹")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .glassCapsule()
                        Spacer()
                    }
                    .padding(8)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private var badgeText: String {
        if let t = selectedTrip {
            return "回放 · \(Metrics.dayLabel(t.start)) · \(String(format: "%.1f", t.km)) km"
        }
        if parkedNow { return "本次行程 · 已停车" }
        if !obd.live.connected && !obd.live.tripActive && obd.live.tripKm < 0.05 { return "本次行程 · 未开始" }
        return "本次行程 · " + (obd.live.tripActive ? "进行中" : "已结束")
    }

    private var replayBar: some View {
        HStack(spacing: 8) {
            Button {
                if replayPlaying { replayPlaying = false; return }
                guard points.count >= 2 else { return }
                if replayFrac >= 1 { replayFrac = 0 }
                replayPlaying = true
            } label: {
                Image(systemName: replayPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 30)
            }
            .glassButton()
            .disabled(points.count < 2)

            Slider(value: Binding(get: { replayFrac }, set: { v in
                replayPlaying = false
                replayFrac = v
            }), in: 0...1)
            .tint(.green)
            .disabled(points.count < 2)

            Text(Metrics.clockText(replayFrac * dur) + " / " + Metrics.clockText(dur))
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .lineLimit(1)
                .frame(minWidth: 78, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCapsule()
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    // MARK: - 统计

    private var statsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            statTile("里程 km", String(format: "%.1f", statKm))
            statTile("时长", Metrics.shortDur(statDur))
            statTile("均油耗", statAvgL100 > 0 ? String(format: "%.1f", statAvgL100) : "—")
            statTile("均速 km/h", statAvgSpeed > 0 ? String(Int(statAvgSpeed.rounded())) : "—")
            statTile("最高 km/h", statMax > 0 ? String(Int(statMax.rounded())) : "—")
            statTile("评分", statScore.map { String($0) } ?? "—")
        }
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
            Text(value).font(.system(size: 22, weight: .bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .glassCard(cornerRadius: 20)
    }

    private var extraLine: some View {
        let fuelText = "油费 ¥" + String(format: "%.1f", statFuelL * settings.fuelPrice)
        let harshText = "急加 \(statHarshA) · 急刹 \(statHarshB)"
        let bestText = obd.live.accelBest > 0 ? String(format: "%.1fs", obd.live.accelBest) : "—"
        let lastText = obd.live.accelTime > 0 ? String(format: "%.1fs", obd.live.accelTime) : "—"
        let line = fuelText + " · " + harshText + " · 0-100 最佳 " + bestText + " · 上次 " + lastText
        return Text(line)
            .font(.system(size: 11.5))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            Button("新行程") { obd.newTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
            Button("保存") { obd.endTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
            Button(obd.live.accelRunning ? "测试中…" : (obd.live.accelArmed ? "取消" : "0-100")) { obd.toggleAccel() }
                .glassButton()
            Button("清零") { obd.resetTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
        }
        .font(.system(size: 14))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 行程记录列表

    private var tripList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("行程记录").font(.system(size: 15, weight: .bold))
                Text("点选查看轨迹 / 回放").font(.system(size: 12)).foregroundColor(.secondary)
                Spacer()
            }
            .padding(.top, 2)

            let live = obd.live
            tripRow(id: nil,
                    title: live.tripActive ? "本次行程（进行中）" : (live.tripKm > 0.05 ? "本次行程（已结束）" : "本次行程（未开始）"),
                    sub: "\(Metrics.shortDur(live.tripSeconds)) · 均油耗 \(live.avgL100 > 0 ? String(format: "%.1f", live.avgL100) : "—") · 评分 \(live.tripKm > 0.05 ? String(Metrics.tripScore(live)) : "—")",
                    km: String(format: "%.1f", live.tripKm))

            ForEach(trips.trips) { t in
                tripRow(id: t.id,
                        title: Metrics.dayLabel(t.start),
                        sub: "\(Metrics.shortDur(t.dur)) · 均速 \(Int(t.avgSpeed.rounded())) km/h · \(String(format: "%.1f", t.avgL100)) L/100km · 评分 \(t.score)",
                        km: String(format: "%.1f", t.km))
            }
        }
    }

    private func tripRow(id: UUID?, title: String, sub: String, km: String) -> some View {
        let selected = (selectedTripId == id)
        return Button {
            selectedTripId = id
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title).font(.system(size: 13.5)).foregroundColor(.primary).lineLimit(1)
                        Spacer()
                        Text(km + " km").font(.system(size: 15, weight: .bold)).foregroundColor(.primary)
                    }
                    Text(sub).font(.system(size: 11.5)).foregroundColor(.secondary).lineLimit(1)
                }
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(selected ? Color.black : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(selected ? Color.green : Color(.tertiarySystemFill), in: Circle())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .glassCard(cornerRadius: 22, tint: selected ? Color.green.opacity(0.45) : nil)
        }
        .buttonStyle(.plain)
    }
}
