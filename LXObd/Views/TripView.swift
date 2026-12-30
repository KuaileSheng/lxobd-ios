import SwiftUI
import Combine
import MapKit

struct TripView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var vSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var showSettings: Bool

    @State private var selectedTripId: UUID? = nil      // nil = 本次行程
    @State private var replayFrac: Double = 1.0
    @State private var replayPlaying = false
    @State private var fitToken = 0
    @State private var mapExpanded = false
    @State private var following = false
    @State private var centerToken = 0
    @State private var showPerf = false
    @State private var detailTarget: TripIdBox?
    @State private var pendingDeleteTrip: Trip?
    @State private var showDeleteTripConfirm = false
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var isLandscape: Bool { vSize == .compact }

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
        return obd.live.tripPhase == .engineOffPending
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

    private var targetCoordinate: CLLocationCoordinate2D? {
        if selectedTrip != nil {
            guard !points.isEmpty else { return nil }
            let f = min(1, max(0, replayFrac))
            let idx = min(points.count - 1, max(0, Int(Double(points.count - 1) * f)))
            let p = points[idx]
            return CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)
        }
        if let c = location.current { return c }
        if let p = location.points.last { return CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon) }
        return nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if mapExpanded {
                    expandedMap
                } else if isLandscape {
                    landscapeLayout
                } else {
                    portraitLayout
                }
            }
            .navigationTitle("行程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isLandscape || mapExpanded ? Visibility.hidden : Visibility.visible, for: .navigationBar)
            .sheet(isPresented: $showPerf) { PerformanceView() }
            .sheet(item: $detailTarget) { box in TripDetailView(tripId: box.id) }
            .confirmationDialog("删除这段行程？", isPresented: $showDeleteTripConfirm,
                                titleVisibility: .visible, presenting: pendingDeleteTrip) { t in
                Button("删除", role: .destructive) { deleteTrip(t) }
                Button("取消", role: .cancel) { }
            } message: { _ in
                Text("删除后不可恢复。")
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
                following = false
            }
        }
    }

    // MARK: - 布局

    private var portraitLayout: some View {
        VStack(spacing: 0) {
            mapArea
                .frame(height: 290)
            replayBar
            ScrollView {
                VStack(spacing: 8) {
                    statsGrid
                    extraLine
                    actionButtons
                    exportRow
                    tripList
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 18)
            }
        }
    }

    private var landscapeLayout: some View {
        GeometryReader { geo in
            HStack(spacing: 8) {
                mapArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ScrollView {
                    VStack(spacing: 8) {
                        replayBar
                        statsGrid
                        extraLine
                        actionButtons
                        exportRow
                        tripList
                    }
                    .padding(.vertical, 6)
                }
                .frame(width: min(380, geo.size.width * 0.44))
            }
            .padding(.leading, 10)
        }
    }

    private var expandedMap: some View {
        ZStack {
            mapLayer
                .ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    badgeView
                    Spacer()
                    GlassIconButton(systemName: "xmark", label: "关闭全屏地图") { mapExpanded = false }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
                HStack {
                    Spacer()
                    mapControlsColumn
                        .padding(.trailing, 12)
                }
                replayBar
                    .padding(.bottom, 10)
            }
        }
    }

    // MARK: - 地图

    private var mapLayer: some View {
        TripMapView(points: points, frac: replayFrac, fitToken: fitToken,
                    dark: colorScheme == .dark, parked: parkedNow,
                    mapType: settings.mapStyle == "hybrid" ? .hybrid : .standard,
                    showsUserLocation: selectedTripId == nil,
                    follow: following,
                    target: targetCoordinate,
                    centerToken: centerToken,
                    reduceMotion: reduceMotion,
                    onUserPan: { following = false })
    }

    private var mapArea: some View {
        ZStack(alignment: .topLeading) {
            mapLayer
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.5))
            badgeView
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
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    mapControlsColumn
                }
            }
            .padding(8)
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private var mapControlsColumn: some View {
        VStack(spacing: 2) {
            Button {
                locate()
            } label: {
                Image(systemName: following ? "location.fill" : "location")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(following ? DS.accent : .primary)
                    .frame(width: 38, height: 38)
                    .glassCircle()
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(targetCoordinate == nil ? 0.45 : 1)
            .accessibilityLabel(following ? "停止跟随定位" : "定位到当前位置")

            Button {
                settings.mapStyle = settings.mapStyle == "hybrid" ? "standard" : "hybrid"
            } label: {
                Image(systemName: settings.mapStyle == "hybrid" ? "globe.americas.fill" : "map")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 38, height: 38)
                    .glassCircle()
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(settings.mapStyle == "hybrid" ? "切换为标准地图" : "切换为混合卫星地图")

            if !mapExpanded {
                Button {
                    mapExpanded = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 38, height: 38)
                        .glassCircle()
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全屏地图")
            }
        }
    }

    private func locate() {
        guard targetCoordinate != nil else { return }
        following = true
        centerToken += 1
    }

    private var badgeView: some View {
        Text(badgeText)
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassCapsule()
    }

    private var badgeText: String {
        if let t = selectedTrip {
            return "回放 · \(tripTitle(t)) · \(String(format: "%.1f", t.km)) km"
        }
        switch obd.live.tripPhase {
        case .recording:
            return "● 记录中 · 本次行程"
        case .engineOffPending:
            let rem = max(0, Int(settings.engineOffEndDelay - obd.live.engineOffElapsed))
            return "已熄火 · \(rem)s 后自动结束"
        case .idle:
            if !obd.live.connected && !obd.live.tripActive && obd.live.tripKm < 0.05 { return "本次行程 · 未开始" }
            return "待命 · 等待点火"
        }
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
            .tint(DS.accent)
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
        .padding(.top, isLandscape ? 0 : 8)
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
            Text(value).font(DS.num(22)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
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
        let bBest = settings.brakeBestBySpeed[String(settings.brakeStartSpeed)] ?? 0
        let brakeText = bBest > 0 ? String(format: "%.1fm", bBest) : "—"
        let line = fuelText + " · " + harshText + " · 0-100 " + bestText + " · 刹车 " + brakeText
        return Text(line)
            .font(.system(size: 11.5))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(2)
    }

    private var actionButtons: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
            Button("新行程") { obd.newTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
            Button("保存") { obd.endTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
            Button("性能测试") { showPerf = true }
                .glassButton()
            Button("清零") { obd.resetTrip(); selectedTripId = nil; fitToken += 1 }
                .glassButton()
        }
        .font(.system(size: 14))
    }

    @ViewBuilder
    private var exportRow: some View {
        if let t = exportTrip {
            ExportButtons(trip: t).equatable()
        }
    }

    private var exportTrip: Trip? {
        if let t = selectedTrip { return t }
        guard location.points.count >= 2 else { return nil }
        let l = obd.live
        return Trip(start: l.tripStart, dur: max(1, l.tripSeconds), km: l.tripKm, fuelL: l.tripFuelL,
                    maxSpeed: l.tripMaxSpeed, harshAccel: l.harshAccel, harshBrake: l.harshBrake,
                    score: Metrics.tripScore(l), points: location.points, end: Date())
    }

    // MARK: - 行程记录列表

    private var liveTripTitle: String {
        switch obd.live.tripPhase {
        case .recording: return "本次行程（记录中）"
        case .engineOffPending: return "本次行程（已熄火，等待结束）"
        case .idle: return obd.live.tripKm > 0.05 ? "本次行程（已结束）" : "本次行程（待命）"
        }
    }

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
                    title: liveTripTitle,
                    sub: "\(Metrics.shortDur(live.tripSeconds)) · 均油耗 \(live.avgL100 > 0 ? String(format: "%.1f", live.avgL100) : "—") · 评分 \(live.tripKm > 0.05 ? String(Metrics.tripScore(live)) : "—")",
                    km: String(format: "%.1f", live.tripKm))

            ForEach(trips.trips) { t in
                tripRow(id: t.id,
                        title: tripTitle(t),
                        sub: "\(Metrics.dayLabel(t.start)) · \(Metrics.shortDur(t.dur)) · 均速 \(Int(t.avgSpeed.rounded())) km/h · \(String(format: "%.1f", t.avgL100)) L/100km · 评分 \(t.score)",
                        km: String(format: "%.1f", t.km),
                        onDetail: { detailTarget = TripIdBox(id: t.id) },
                        onDelete: { pendingDeleteTrip = t; showDeleteTripConfirm = true })
            }
        }
    }

    private func deleteTrip(_ t: Trip) {
        if selectedTripId == t.id { selectedTripId = nil }
        trips.deleteTrip(id: t.id)
        toast.show("已删除行程")
    }

    private func tripTitle(_ t: Trip) -> String {
        if let n = t.name, !n.isEmpty { return n }
        return Metrics.dayLabel(t.start)
    }

    private func tripRow(id: UUID?, title: String, sub: String, km: String,
                         onDetail: (() -> Void)? = nil, onDelete: (() -> Void)? = nil) -> some View {
        let selected = (selectedTripId == id)
        return HStack(spacing: 2) {
            Button {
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
                        .background(selected ? DS.accent : Color(.tertiarySystemFill), in: Circle())
                }
                .padding(.leading, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let onDetail = onDetail, let onDelete = onDelete {
                Menu {
                    Button {
                        onDetail()
                    } label: {
                        Label("详情 / 重命名", systemImage: "info.circle")
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("更多操作：\(title)")
            } else {
                Spacer().frame(width: 8)
            }
        }
        .glassCard(cornerRadius: 22, tint: selected ? DS.accent.opacity(0.35) : nil)
        .contextMenu {
            if let onDetail = onDetail {
                Button {
                    onDetail()
                } label: {
                    Label("详情 / 重命名", systemImage: "info.circle")
                }
            }
            if let onDelete = onDelete {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }
}

struct TripIdBox: Identifiable {
    let id: UUID
}

/// 导出 GPX / CSV（Equatable，避免回放时频繁写文件）
private struct ExportButtons: View, Equatable {
    let trip: Trip

    static func == (l: ExportButtons, r: ExportButtons) -> Bool {
        l.trip.points.count == r.trip.points.count && l.trip.km == r.trip.km && l.trip.points.last?.t == r.trip.points.last?.t
    }

    var body: some View {
        if let gpx = TripExport.fileURL(trip: trip, kind: .gpx),
           let csv = TripExport.fileURL(trip: trip, kind: .csv) {
            HStack(spacing: 8) {
                ShareLink(item: gpx) {
                    Label("导出 GPX 轨迹", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                }
                .glassButton()
                ShareLink(item: csv) {
                    Label("导出 CSV 数据", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                }
                .glassButton()
            }
        }
    }
}
