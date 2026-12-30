import SwiftUI
import Charts

struct FuelView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.verticalSizeClass) private var vSize
    @Binding var showSettings: Bool
    @State private var showAdd = false

    private var isLandscape: Bool { vSize == .compact }
    private var calcs: [FuelCalc] { trips.fuelCalcs() }
    private var calcsWithL100: [FuelCalc] { calcs.filter { $0.l100 != nil } }

    private var monthTrips: [Trip] {
        let cal = Calendar.current
        return trips.trips.filter { cal.isDate($0.start, equalTo: Date(), toGranularity: .month) }
    }
    private var monthKm: Double {
        var km = monthTrips.reduce(0) { $0 + $1.km }
        if Calendar.current.isDate(obd.live.tripStart, equalTo: Date(), toGranularity: .month) {
            km += obd.live.tripKm
        }
        return km
    }
    private var monthFuel: Double {
        var f = monthTrips.reduce(0) { $0 + $1.fuelL }
        if Calendar.current.isDate(obd.live.tripStart, equalTo: Date(), toGranularity: .month) {
            f += obd.live.tripFuelL
        }
        return f
    }
    private var monthCost: Double { monthFuel * settings.fuelPrice }
    private var monthAvg: Double { monthKm > 0.5 ? monthFuel / monthKm * 100 : 0 }

    var body: some View {
        NavigationStack {
            Group {
                if isLandscape {
                    HStack(alignment: .top, spacing: 8) {
                        ScrollView {
                            VStack(spacing: 8) {
                                tilesSection
                                addButton
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 6)
                            .padding(.bottom, 18)
                        }
                        ScrollView {
                            VStack(spacing: 8) {
                                chartCard
                                listSection
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 6)
                            .padding(.bottom, 18)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            tilesSection
                            addButton
                            chartCard
                            listSection
                        }
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, 18)
                    }
                }
            }
            .navigationTitle("油耗记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .sheet(isPresented: $showAdd) { AddFuelSheet() }
        }
    }

    private var tilesSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                bigTile("瞬时油耗 L/100km", Metrics.value(for: "instant", live: obd.live, s: settings))
                bigTile("平均油耗 L/100km", Metrics.value(for: "avg", live: obd.live, s: settings))
            }
            HStack(spacing: 8) {
                smallTile("燃油余量 %", Metrics.value(for: "fuel", live: obd.live, s: settings))
                smallTile("消耗率 L/h", Metrics.value(for: "fuelRate", live: obd.live, s: settings))
                smallTile("本次耗油 L", Metrics.value(for: "tripFuelL", live: obd.live, s: settings))
                smallTile("本次油费 ¥", Metrics.value(for: "tripCost", live: obd.live, s: settings))
            }
            HStack(spacing: 8) {
                smallTile("油价 元/L", String(format: "%.2f", settings.fuelPrice))
                smallTile("本月里程 km", String(format: "%.1f", monthKm))
                smallTile("本月油费 ¥", String(format: "%.0f", monthCost))
                smallTile("本月均油耗", monthAvg > 0 ? String(format: "%.1f", monthAvg) : "—")
            }
        }
    }

    private var addButton: some View {
        Button {
            showAdd = true
        } label: {
            Label("记一笔加油", systemImage: "plus")
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .glassButton(prominent: true)
        .tint(DS.accent)
    }

    private func bigTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(DS.num(34)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassCard(cornerRadius: DS.Radius.tile)
    }

    private func smallTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11.5)).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(DS.num(22)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .glassCard(cornerRadius: 20)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("实测油耗趋势（L/100km · 两次加油间计算）")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            if calcsWithL100.isEmpty {
                Text("暂无实测数据：添加两次加油记录后自动计算")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
            } else {
                Chart(calcsWithL100) { r in
                    BarMark(
                        x: .value("日期", Metrics.mmdd(r.rec.date)),
                        y: .value("L/100km", r.l100 ?? 0)
                    )
                    .foregroundStyle(DS.accent)
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        Text(String(format: "%.1f", r.l100 ?? 0))
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .chartYScale(domain: 0...10)
                .frame(height: isLandscape ? 130 : 170)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: DS.Radius.tile)
    }

    private var listSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("加油记录").font(.system(size: 15, weight: .bold))
            if calcs.isEmpty {
                Text("暂无加油记录").font(.system(size: 13)).foregroundColor(.secondary)
            } else {
                ForEach(Array(calcs.reversed())) { r in
                    HStack(spacing: 8) {
                        Text(Metrics.mmdd(r.rec.date))
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .frame(width: 44, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(format: "%.1f L · ¥%.1f · 单价 %.2f", r.rec.liters, r.rec.liters * r.rec.price, r.rec.price))
                                .font(.system(size: 14))
                            Text("里程表 \(Int(r.rec.odo)) km")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if let l = r.l100 {
                            HStack(spacing: 2) {
                                Text(String(format: "%.1f", l))
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(DS.accent)
                                Text("L/100km")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            Text("首次记录").font(.system(size: 11)).foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .glassCard(cornerRadius: 20)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AddFuelSheet: View {
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var odoText = ""
    @State private var costText = "300"
    @State private var priceText = ""
    @State private var hint = ""
    @State private var errorMsg = ""

    private var odo: Double? { Double(odoText) }
    private var cost: Double? { Double(costText) }
    private var price: Double? { Double(priceText) }

    var body: some View {
        NavigationStack {
            Form {
                Section("加油信息") {
                    HStack {
                        Text("里程表读数 (km)")
                        TextField("如 68720", text: $odoText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("加油金额 (元)")
                        TextField("300", text: $costText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("油价 (元/L)")
                        TextField("7.85", text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    if !hint.isEmpty {
                        Text(hint).font(.footnote).foregroundColor(.secondary)
                    }
                    if !errorMsg.isEmpty {
                        Text(errorMsg).font(.footnote).foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("记一笔加油")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let o = odo, let c = cost, let p = price else {
                            errorMsg = "请输入有效数字"
                            return
                        }
                        if trips.addFuel(odo: o, cost: c, price: p) {
                            settings.fuelPrice = (p * 100).rounded() / 100
                            dismiss()
                        } else {
                            errorMsg = "里程表读数需大于上次记录（\(Int(trips.lastOdo)) km）"
                        }
                    }
                }
            }
            .onAppear {
                if odoText.isEmpty { odoText = String(Int(trips.lastOdo + 480)) }
                if priceText.isEmpty { priceText = String(format: "%.2f", settings.fuelPrice) }
                updateHint()
            }
            .onChange(of: odoText) { _ in updateHint() }
            .onChange(of: costText) { _ in updateHint() }
            .onChange(of: priceText) { _ in updateHint() }
        }
    }

    private func updateHint() {
        guard let o = odo, let c = cost, let p = price, p > 0, c > 0 else {
            hint = ""
            return
        }
        let last = trips.lastOdo
        if o <= last {
            hint = "里程表读数需大于上次记录（\(Int(last)) km）"
            return
        }
        let liters = c / p
        let l100 = liters / (o - last) * 100
        hint = String(format: "约 %.2f L · 实测油耗 %.1f L/100km（上次 %.0f km）", liters, l100, last)
    }
}
