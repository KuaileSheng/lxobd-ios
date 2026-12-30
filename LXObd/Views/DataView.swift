import SwiftUI

struct DataView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Binding var showSettings: Bool
    @State private var cat = 0

    private let cats = ["温度", "进气·动力", "燃油·电气"]

    private struct Item: Identifiable {
        let id: String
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

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(items) { it in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.label).font(.system(size: 12.5)).foregroundColor(.secondary).lineLimit(1)
                                Text(it.value).font(.system(size: it.big ? 34 : 24, weight: .bold))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.5)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .glassCard(cornerRadius: 22)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 18)
                }
            }
            .navigationTitle("数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
        }
    }

    private var items: [Item] {
        let l = obd.live
        let s = settings
        func it(_ key: String, _ label: String, big: Bool = false) -> Item {
            Item(id: key, label: label, value: Metrics.value(for: key, live: l, s: s), big: big)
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
        default:
            return [it("fuel", "燃油余量 %", big: true), it("distClear", "清码后里程 km", big: true),
                    it("fuelRate", "燃油消耗率 L/h"), it("stft", "短期修正 %"),
                    it("ltft", "长期修正 %"), it("voltage", "电压 V"),
                    it("runtime", "运行时间"), it("iat", "进气温度 °C"),
                    it("ambient", "环境温度 °C"), it("oil", "机油温度 °C")]
        }
    }
}
