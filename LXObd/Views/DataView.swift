import SwiftUI

struct DataView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.verticalSizeClass) private var vSize
    @Binding var showSettings: Bool
    @State private var cat = 0
    @State private var showLogs = false
    @State private var showVoltage = false
    @State private var showCustom = false

    private let cats = ["温度", "进气·动力", "燃油·电气", "自定义"]
    private var isLandscape: Bool { vSize == .compact }

    private struct Item: Identifiable {
        let id: String
        let key: String
        let label: String
        let value: String
        let big: Bool
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 6) {
                Picker("分类", selection: $cat) {
                    ForEach(0..<cats.count, id: \.self) { i in
                        Text(cats[i]).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 10)
                .padding(.top, 4)

                if cat == 3 && settings.customPids.isEmpty {
                    Spacer()
                    EmptyStateView(icon: "slider.horizontal.3", title: "暂无自定义 PID",
                                   message: "点击右上角菜单 → 自定义 PID 添加（如变速箱油温）",
                                   actionTitle: "添加自定义 PID") {
                        showCustom = true
                    }
                    .padding(.horizontal, 10)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(items) { it in
                                TileView(label: it.label,
                                         value: it.value,
                                         big: it.big && !isLandscape,
                                         accent: DS.metricColor(for: it.key),
                                         spark: obd.trends[it.key] ?? [])
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 18)
                    }
                }
            }
            .navigationTitle("数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            if obd.dataLogActive {
                                obd.stopDataLog()
                                toast.show("已停止数据记录")
                            } else {
                                obd.startDataLog()
                                toast.show(obd.dataLogActive ? "已开始数据记录" : "无法开始：性能测试中或文件错误")
                            }
                        } label: {
                            Label(obd.dataLogActive ? "停止数据记录" : "开始数据记录", systemImage: obd.dataLogActive ? "stop.circle" : "record.circle")
                        }
                        Button { showLogs = true } label: { Label("记录文件", systemImage: "folder") }
                        Button { showVoltage = true } label: { Label("电压历史", systemImage: "bolt") }
                        Button { showCustom = true } label: { Label("自定义 PID", systemImage: "slider.horizontal.3") }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("更多数据功能")
                }
            }
            .sheet(isPresented: $showLogs) { DataLogView() }
            .sheet(isPresented: $showVoltage) { VoltageHistoryView() }
            .sheet(isPresented: $showCustom) { CustomPidView() }
        }
    }

    private var columns: [GridItem] {
        let n = isLandscape ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: n)
    }

    private var items: [Item] {
        let l = obd.live
        let s = settings
        func it(_ key: String, _ label: String, big: Bool = false) -> Item {
            Item(id: key, key: key, label: label, value: Metrics.value(for: key, live: l, s: s), big: big)
        }
        switch cat {
        case 0:
            return [it("coolant", "水温 °C", big: true), it("oil", "机油温度 °C", big: true),
                    it("iat", "进气温度 °C"), it("ambient", "环境温度 °C"),
                    it("voltage", "电压 V"), it("fuel", "燃油 %")]
        case 1:
            return [it("boost", "增压 " + s.pressureUnit, big: true), it("map", "歧管压力 " + s.pressureUnit, big: true),
                    it("maf", "空气流量 g/s"), it("throttle", "节气门 %"),
                    it("load", "负荷 %"), it("timing", "点火提前角 °"),
                    it("lam", "当量比 λ"), it("afr", "空燃比"),
                    it("voltage", "电压 V"), it("iat", "进气温度 °C")]
        case 2:
            return [it("fuel", "燃油余量 %", big: true), it("distClear", "清码后里程 km", big: true),
                    it("fuelRate", "燃油消耗率 L/h"), it("stft", "短期修正 %"),
                    it("ltft", "长期修正 %"), it("voltage", "电压 V"),
                    it("runtime", "运行时间"), it("iat", "进气温度 °C"),
                    it("ambient", "环境温度 °C"), it("oil", "机油温度 °C")]
        default:
            return settings.customPids.filter { $0.enabled }.map { cp in
                let v = obd.customValues[cp.id]
                let val: String = v.map { String(format: "%.2f", $0) } ?? (obd.customErrors[cp.id] != nil ? "错误" : "—")
                let label = (cp.shortName.isEmpty ? cp.name : cp.shortName) + (cp.unit.isEmpty ? "" : " " + cp.unit)
                return Item(id: cp.id, key: "custom", label: label, value: val, big: false)
            }
        }
    }
}
