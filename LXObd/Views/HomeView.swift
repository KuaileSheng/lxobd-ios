import SwiftUI

struct HomeView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Binding var showSettings: Bool
    @State private var editMode = false
    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 6) {
                statusBar
                if obd.live.alarmMask != 0 && !obd.live.alarmText.isEmpty {
                    HStack {
                        Text("⚠ " + obd.live.alarmText)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.red.opacity(0.88), in: Capsule())
                    .padding(.horizontal, 10)
                }
                if editMode { editBar }
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(rows.indices, id: \.self) { ri in
                            HStack(spacing: 8) {
                                ForEach(rows[ri]) { w in
                                    widgetView(w)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 16)
                }
            }
            .navigationTitle("LX OBD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(editMode ? "完成" : "自定义") { editMode.toggle() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .sheet(isPresented: $showPicker) { WidgetPicker() }
        }
    }

    private var rows: [[HomeWidget]] {
        var out: [[HomeWidget]] = []
        var cur: [HomeWidget] = []
        for w in settings.homeWidgets {
            if w.span >= 2 {
                if !cur.isEmpty { out.append(cur); cur = [] }
                out.append([w])
            } else {
                cur.append(w)
                if cur.count == 2 { out.append(cur); cur = [] }
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            Text(statusText)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            Button {
                if obd.live.connected || obd.live.connecting { obd.disconnect() } else { obd.connect() }
            } label: {
                Text(obd.live.connecting ? "连接中…" : (obd.live.connected ? "断开" : "连接 OBD"))
                    .font(.system(size: 13, weight: .semibold))
            }
            .glassButton()
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
    }

    private var statusText: String {
        let l = obd.live
        if l.connected {
            var s = "已连接 · \(l.device)"
            if !l.protocolShort.isEmpty { s += " · \(l.protocolShort)" }
            if l.cycleMs > 0 { s += " · \(l.cycleMs)ms" }
            return s
        }
        return l.status
    }

    private var editBar: some View {
        HStack(spacing: 8) {
            Menu("布局方案") {
                ForEach(WidgetCatalog.presets.indices, id: \.self) { i in
                    Button(WidgetCatalog.presets[i].name) {
                        settings.homeWidgets = WidgetCatalog.presets[i].items
                    }
                }
            }
            .glassButton()
            .controlSize(.small)
            Spacer()
            Text("已用 \(settings.homeWidgets.count) 项")
                .font(.caption)
                .foregroundColor(.secondary)
            Button {
                showPicker = true
            } label: {
                Label("添加组件", systemImage: "plus")
                    .font(.system(size: 13))
            }
            .glassButton(prominent: true)
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private func widgetView(_ w: HomeWidget) -> some View {
        let info = WidgetCatalog.info(w.id)
        let key = WidgetCatalog.key(w.id)
        let isDial = info?.isDial ?? false
        let height: CGFloat = isDial ? (w.span >= 2 ? 210 : 150) : (w.span >= 2 ? 74 : 70)
        ZStack(alignment: .topTrailing) {
            if isDial {
                DialGaugeView(spec: Metrics.dial(for: key, live: obd.live, s: settings))
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .glassCard(cornerRadius: 26)
            } else {
                TileView(label: Metrics.tileLabel(for: key, s: settings),
                         value: Metrics.value(for: key, live: obd.live, s: settings),
                         big: w.span >= 2)
                    .frame(height: height)
            }
            if editMode {
                HStack(spacing: 4) {
                    Button {
                        if let idx = settings.homeWidgets.firstIndex(of: w) {
                            settings.homeWidgets[idx].span = w.span >= 2 ? 1 : 2
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                            .padding(5)
                            .glassCircle()
                    }
                    Button {
                        settings.homeWidgets.removeAll { $0.id == w.id }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .padding(5)
                            .glassCircle()
                    }
                }
                .padding(6)
            }
        }
    }
}

struct WidgetPicker: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("指针式组件") {
                    ForEach(WidgetCatalog.all.filter { info in info.isDial && !settings.homeWidgets.contains { $0.id == info.id } }) { info in
                        Button {
                            settings.homeWidgets.append(HomeWidget(id: info.id, span: info.defSpan))
                            dismiss()
                        } label: {
                            HStack {
                                Text(info.name)
                                Spacer()
                                Image(systemName: "plus.circle")
                            }
                        }
                    }
                }
                Section("数字组件") {
                    ForEach(WidgetCatalog.all.filter { info in !info.isDial && !settings.homeWidgets.contains { $0.id == info.id } }) { info in
                        Button {
                            settings.homeWidgets.append(HomeWidget(id: info.id, span: info.defSpan))
                            dismiss()
                        } label: {
                            HStack {
                                Text(info.name)
                                Spacer()
                                Image(systemName: "plus.circle")
                            }
                        }
                    }
                }
            }
            .navigationTitle("添加组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
        }
    }
}
