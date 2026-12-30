import SwiftUI
import Charts

private struct SpeedPoint: Identifiable {
    let id = UUID()
    let t: Double
    let v: Double
}

/// 行程详情：改名、速度曲线、统计、导出、删除
struct TripDetailView: View {
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    let tripId: UUID

    @State private var name: String = ""
    @State private var loaded = false
    @State private var showDeleteConfirm = false

    private var trip: Trip? { trips.trip(id: tripId) }

    var body: some View {
        NavigationStack {
            Group {
                if let t = trip {
                    content(t)
                } else {
                    EmptyStateView(icon: "map", title: "行程已删除", message: "返回列表查看其他行程")
                        .padding(10)
                }
            }
            .navigationTitle("行程详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveName() }.disabled(trip == nil)
                }
            }
            .alert("删除这段行程？", isPresented: $showDeleteConfirm) {
                Button("删除", role: .destructive) {
                    trips.deleteTrip(id: tripId)
                    toast.show("已删除行程")
                    dismiss()
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("删除后不可恢复。")
            }
            .onAppear {
                if !loaded, let t = trip {
                    name = t.name ?? ""
                    loaded = true
                }
            }
        }
    }

    private func saveName() {
        guard var t = trip else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        t.name = trimmed.isEmpty ? nil : trimmed
        trips.updateTrip(t)
        toast.show("已保存行程名称")
        dismiss()
    }

    @ViewBuilder
    private func content(_ t: Trip) -> some View {
        ScrollView {
            VStack(spacing: 8) {
                nameCard(t)
                statsGrid(t)
                speedChartCard(t)
                infoCard(t)
                exportRow(t)
                Button("删除这段行程", role: .destructive) {
                    showDeleteConfirm = true
                }
                .glassButton()
                .frame(maxWidth: .infinity)
            }
            .padding(10)
        }
    }

    private func nameCard(_ t: Trip) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("行程名称").font(.system(size: 12, weight: .semibold)).foregroundColor(.secondary)
            TextField("未命名行程（自动使用日期时间）", text: $name)
                .font(.system(size: 17, weight: .semibold))
                .textFieldStyle(.plain)
            Text("留空则显示日期时间；保存行程时会自动按起终点生成名称")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.card)
    }

    private func statsGrid(_ t: Trip) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            statTile("里程 km", String(format: "%.1f", t.km))
            statTile("时长", Metrics.shortDur(t.dur))
            statTile("均油耗", t.avgL100 > 0 ? String(format: "%.1f", t.avgL100) : "—")
            statTile("均速 km/h", t.avgSpeed > 0 ? String(Int(t.avgSpeed.rounded())) : "—")
            statTile("最高 km/h", t.maxSpeed > 0 ? String(Int(t.maxSpeed.rounded())) : "—")
            statTile("评分", String(t.score))
            statTile("急加速", String(t.harshAccel))
            statTile("急刹车", String(t.harshBrake))
            statTile("耗油 L", String(format: "%.1f", t.fuelL))
        }
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
            Text(value).font(DS.num(20)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .glassCard(cornerRadius: 18)
    }

    private func speedChartCard(_ t: Trip) -> some View {
        let data = speedPoints(t)
        return VStack(alignment: .leading, spacing: 6) {
            Text("速度曲线").font(.system(size: 15, weight: .bold))
            if data.count < 2 {
                Text("轨迹点不足，无法绘制速度曲线").font(.system(size: 13)).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 16)
            } else {
                Chart(data) { p in
                    LineMark(x: .value("时间", p.t), y: .value("车速", p.v))
                        .foregroundStyle(DS.metricColor(for: "speed"))
                        .interpolationMethod(.catmullRom)
                }
                .chartXAxis(.hidden)
                .chartYScale(domain: 0...max(60, (data.map { $0.v }.max() ?? 100) * 1.1))
                .frame(height: 160)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.card)
    }

    private func speedPoints(_ t: Trip) -> [SpeedPoint] {
        let pts = t.points
        guard pts.count >= 2 else { return [] }
        let start = pts[0].t
        let strideN = max(1, pts.count / 200)
        var out: [SpeedPoint] = []
        var i = 0
        while i < pts.count {
            let p = pts[i]
            out.append(SpeedPoint(t: max(0, p.t - start), v: max(0, p.v)))
            i += strideN
        }
        return out
    }

    private func infoCard(_ t: Trip) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            infoRow("开始", Metrics.dayLabel(t.start))
            infoRow("结束", Metrics.dayLabel(t.endDate))
            if let s = t.startPlace, !s.isEmpty { infoRow("起点", s) }
            if let e = t.endPlace, !e.isEmpty { infoRow("终点", e) }
            infoRow("轨迹点", "\(t.points.count) 个")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20)
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 12)).foregroundColor(.secondary)
            Spacer()
            Text(v).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
    }

    @ViewBuilder
    private func exportRow(_ t: Trip) -> some View {
        if let gpx = TripExport.fileURL(trip: t, kind: .gpx),
           let csv = TripExport.fileURL(trip: t, kind: .csv) {
            HStack(spacing: 8) {
                ShareLink(item: gpx) {
                    Label("导出 GPX 轨迹", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .glassButton()
                ShareLink(item: csv) {
                    Label("导出 CSV 数据", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .glassButton()
            }
        }
    }
}
