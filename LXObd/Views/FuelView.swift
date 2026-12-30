import SwiftUI
import Charts

enum FuelEditorMode: Identifiable {
    case add
    case edit(FuelRecord)

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let r): return r.id.uuidString
        }
    }
}

struct FuelView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.verticalSizeClass) private var vSize
    @Binding var showSettings: Bool
    @State private var editorMode: FuelEditorMode?
    @State private var pendingDelete: FuelRecord?
    @State private var showDeleteConfirm = false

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
            .sheet(item: $editorMode) { mode in
                FuelEditorSheet(mode: mode)
            }
            .confirmationDialog("删除这条加油记录？", isPresented: $showDeleteConfirm,
                                titleVisibility: .visible, presenting: pendingDelete) { rec in
                Button("删除", role: .destructive) { delete(rec) }
                Button("取消", role: .cancel) { }
            } message: { _ in
                Text("删除后，相邻两次加油区间的实测油耗会重新计算。")
            }
        }
    }

    private func delete(_ rec: FuelRecord) {
        trips.deleteFuel(id: rec.id)
        trips.syncFuelPrice(settings: settings)
        obd.syncWidgetState(now: Date(), force: true, reload: true)
        toast.show("已删除加油记录")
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
            editorMode = .add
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
                EmptyStateView(icon: "fuelpump", title: "还没有加油记录",
                               message: "记录每次加油后自动计算两次加油之间的实测油耗",
                               actionTitle: "记一笔加油") {
                    editorMode = .add
                }
            } else {
                ForEach(Array(calcs.reversed())) { r in
                    fuelRow(r)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fuelRow(_ r: FuelCalc) -> some View {
        HStack(spacing: 6) {
            Text(Metrics.mmdd(r.rec.date))
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(String(format: "%.1f L · ¥%.1f · 单价 %.2f", r.rec.liters, r.rec.liters * r.rec.price, r.rec.price))
                    .font(.system(size: 14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("里程表 \(Int(r.rec.odo)) km")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 2)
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
            Menu {
                Button {
                    editorMode = .edit(r.rec)
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    pendingDelete = r.rec
                    showDeleteConfirm = true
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
            .accessibilityLabel("更多操作：\(Metrics.mmdd(r.rec.date)) 加油记录")
        }
        .padding(.leading, 10)
        .padding(.vertical, 4)
        .padding(.trailing, 2)
        .glassCard(cornerRadius: 20)
        .contextMenu {
            Button {
                editorMode = .edit(r.rec)
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            Button(role: .destructive) {
                pendingDelete = r.rec
                showDeleteConfirm = true
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}

struct FuelEditorSheet: View {
    @EnvironmentObject var trips: TripStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    let mode: FuelEditorMode

    @State private var date: Date
    @State private var odoText: String
    @State private var costText: String
    @State private var priceText: String
    @State private var hint = ""
    @State private var errorMsg = ""

    init(mode: FuelEditorMode) {
        self.mode = mode
        switch mode {
        case .add:
            _date = State(initialValue: Date())
            _odoText = State(initialValue: "")
            _costText = State(initialValue: "300")
            _priceText = State(initialValue: "")
        case .edit(let r):
            _date = State(initialValue: r.date)
            _odoText = State(initialValue: String(Int(r.odo.rounded())))
            _costText = State(initialValue: String(format: "%.0f", r.liters * r.price))
            _priceText = State(initialValue: String(format: "%.2f", r.price))
        }
    }

    private var odo: Double? { Double(odoText) }
    private var cost: Double? { Double(costText) }
    private var price: Double? { Double(priceText) }

    private var editingId: UUID? {
        if case .edit(let r) = mode { return r.id }
        return nil
    }

    private var isEdit: Bool { editingId != nil }

    private func neighbors(for o: Double) -> (prev: FuelRecord?, next: FuelRecord?) {
        let others = trips.fuel.filter { $0.id != editingId }
        let prev = others.filter { $0.odo < o }.max { $0.odo < $1.odo }
        let next = others.filter { $0.odo > o }.min { $0.odo < $1.odo }
        return (prev, next)
    }

    private func validate() -> String? {
        guard let o = odo, let c = cost, let p = price else { return "请输入有效数字" }
        guard o > 0, c > 0, p > 0 else { return "数值需大于 0" }
        if date > Date().addingTimeInterval(86400) { return "日期不能晚于今天" }
        let others = trips.fuel.filter { $0.id != editingId }
        if others.contains(where: { abs($0.odo - o) < 0.001 }) { return "里程与已有记录相同，请检查" }
        let prev = others.filter { $0.odo < o }.max { $0.odo < $1.odo }
        let next = others.filter { $0.odo > o }.min { $0.odo < $1.odo }
        if let p = prev, o <= p.odo { return "里程需大于上一条记录（\(Int(p.odo)) km）" }
        if let n = next, o >= n.odo { return "里程需小于下一条记录（\(Int(n.odo)) km）" }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("加油信息") {
                    DatePicker("日期", selection: $date, displayedComponents: [.date, .hourAndMinute])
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
                if isEdit {
                    Section {
                        Button("删除这条记录", role: .destructive) {
                            if case .edit(let r) = mode {
                                trips.deleteFuel(id: r.id)
                                trips.syncFuelPrice(settings: settings)
                                obd.syncWidgetState(now: Date(), force: true, reload: true)
                                toast.show("已删除加油记录")
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEdit ? "编辑加油记录" : "记一笔加油")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
            .onAppear {
                if odoText.isEmpty { odoText = String(Int(trips.lastOdo + 480)) }
                if priceText.isEmpty {
                    priceText = String(format: "%.2f", trips.latestFuelPrice ?? settings.fuelPrice)
                }
                updateHint()
            }
            .onChange(of: odoText) { _ in updateHint() }
            .onChange(of: costText) { _ in updateHint() }
            .onChange(of: priceText) { _ in updateHint() }
        }
    }

    private func save() {
        if let err = validate() {
            errorMsg = err
            return
        }
        guard let o = odo, let c = cost, let p = price else { return }
        let pRound = (p * 100).rounded() / 100
        let liters = ((c / p) * 100).rounded() / 100
        switch mode {
        case .add:
            if trips.addFuel(odo: o, cost: c, price: pRound, date: date) {
                trips.syncFuelPrice(settings: settings)
                obd.syncWidgetState(now: Date(), force: true, reload: true)
                toast.show("已添加加油记录")
                dismiss()
            } else {
                errorMsg = "里程需大于上次记录（\(Int(trips.lastOdo)) km）"
            }
        case .edit(let old):
            let rec = FuelRecord(id: old.id, date: date, odo: o, liters: liters, price: pRound)
            if trips.updateFuel(rec) {
                trips.syncFuelPrice(settings: settings)
                obd.syncWidgetState(now: Date(), force: true, reload: true)
                toast.show("已更新加油记录")
                dismiss()
            } else {
                errorMsg = "保存失败，请检查输入"
            }
        }
    }

    private func updateHint() {
        guard let o = odo, let c = cost, let p = price, p > 0, c > 0 else {
            hint = ""
            return
        }
        let liters = c / p
        let prev = neighbors(for: o).prev
        if let prev = prev, o > prev.odo {
            let l100 = liters / (o - prev.odo) * 100
            hint = String(format: "约 %.2f L · 实测油耗 %.1f L/100km（上次 %.0f km）", liters, l100, prev.odo)
        } else {
            hint = String(format: "约 %.2f L（首次记录）", liters)
        }
    }
}
