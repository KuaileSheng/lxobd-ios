import SwiftUI
import UIKit

struct DashboardView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Binding var showSettings: Bool
    @Environment(\.verticalSizeClass) private var vSize

    @State private var editMode = false
    @State private var showPicker = false
    @State private var pageIndex = 0
    @State private var bigTarget: BigGaugeTarget?
    @State private var showConnection = false
    @State private var showPerf = false
    @State private var showHUD = false
    @State private var cockpitDismissed = false

    private var isLandscape: Bool { vSize == .compact }
    private var isCockpit: Bool { isLandscape && settings.cockpitAuto && !cockpitDismissed }

    var body: some View {
        NavigationStack {
            Group {
                if isCockpit {
                    cockpit
                } else {
                    portrait
                }
            }
            .navigationTitle(isCockpit ? "" : "LX OBD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isCockpit {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(editMode ? "完成" : "自定义") {
                            if obd.drivingLocked {
                                toast.show("行驶中为安全起见已锁定，请停车后操作")
                            } else {
                                editMode.toggle()
                            }
                        }
                        .opacity(obd.drivingLocked ? 0.45 : 1)
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button { showPerf = true } label: { Image(systemName: "stopwatch") }
                        Button { showHUD = true } label: { Image(systemName: "iphone.landscape") }
                        Button {
                            if obd.drivingLocked {
                                toast.show("行驶中为安全起见已锁定，请停车后操作")
                            } else {
                                showSettings = true
                            }
                        } label: { Image(systemName: "gearshape") }
                        .opacity(obd.drivingLocked ? 0.45 : 1)
                    }
                }
            }
            .toolbar(isCockpit && settings.cockpitHideTabBar ? Visibility.hidden : Visibility.visible, for: .tabBar)
            .sheet(isPresented: $showPicker) { WidgetPicker(pageIndex: pageIndex) }
            .sheet(isPresented: $showConnection) { ConnectionSheet() }
            .sheet(isPresented: $showPerf) { PerformanceView() }
            .fullScreenCover(item: $bigTarget) { t in BigGaugeView(startKey: t.id) }
            .fullScreenCover(isPresented: $showHUD) { HUDView() }
            .onChange(of: settings.dashboardPages.count) { newCount in
                if pageIndex >= newCount { pageIndex = max(0, newCount - 1) }
            }
            .onChange(of: isLandscape) { landscape in
                if !landscape { cockpitDismissed = false }
            }
            .onChange(of: obd.drivingLocked) { locked in
                if locked { editMode = false }
            }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = isCockpit }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .onChange(of: isCockpit) { on in
                UIApplication.shared.isIdleTimerDisabled = on
            }
        }
    }

    // MARK: - 竖屏

    private var portrait: some View {
        VStack(spacing: 6) {
            connectionBar
            alarmBanner
            if editMode { editBar }
            pageHeader
            TabView(selection: $pageIndex) {
                ForEach(settings.dashboardPages.indices, id: \.self) { i in
                    DashboardPageView(page: settings.dashboardPages[i],
                                      editMode: editMode,
                                      onTapDial: { key in bigTarget = BigGaugeTarget(id: key) },
                                      onResize: { w in resize(w, page: i) },
                                      onRemove: { w in remove(w, page: i) })
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .padding(.top, 2)
    }

    private var connectionBar: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                if obd.live.connected {
                    Button { showConnection = true } label: {
                        HStack(spacing: 6) {
                            Circle().fill(DS.accent).frame(width: 8, height: 8)
                            Text(obd.live.device).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                            if !obd.live.protocolShort.isEmpty {
                                Text(obd.live.protocolShort).font(.system(size: 11.5)).foregroundColor(.secondary)
                            }
                            Text(Metrics.voltText(obd.live) + "V")
                                .font(.system(size: 11.5)).monospacedDigit().foregroundColor(.secondary)
                            if obd.live.cycleMs > 0 {
                                Text("\(obd.live.cycleMs)ms").font(.system(size: 11)).foregroundColor(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassCapsule()
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button("断开") { obd.disconnect() }
                        .glassButton()
                        .controlSize(.small)
                } else if obd.live.connecting {
                    Button { showConnection = true } label: {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(obd.live.status).font(.system(size: 12.5)).lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassCapsule()
                    }
                    .buttonStyle(.plain)
                    Spacer()
                } else {
                    Button { showConnection = true } label: {
                        Label("连接 OBD", systemImage: "bolt.horizontal.circle")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .glassButton(prominent: true)
                    .tint(DS.accent)
                }
            }
            if !obd.live.connected && !obd.live.connecting {
                Text(obd.live.status)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var alarmBanner: some View {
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
    }

    private var editBar: some View {
        HStack(spacing: 8) {
            Menu("布局方案") {
                ForEach(WidgetCatalog.presets.indices, id: \.self) { i in
                    Button(WidgetCatalog.presets[i].name) {
                        if settings.dashboardPages.indices.contains(pageIndex) {
                            settings.dashboardPages[pageIndex].items = WidgetCatalog.presets[i].items
                        }
                    }
                }
            }
            .glassButton()
            .controlSize(.small)
            Spacer()
            Text("已用 \(currentItemCount) 项")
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

    private var currentItemCount: Int {
        settings.dashboardPages.indices.contains(pageIndex) ? settings.dashboardPages[pageIndex].items.count : 0
    }

    private var pageHeader: some View {
        HStack(spacing: 6) {
            ForEach(settings.dashboardPages.indices, id: \.self) { i in
                Button {
                    pageIndex = i
                } label: {
                    Text(settings.dashboardPages[i].name)
                        .font(.system(size: 12, weight: pageIndex == i ? .bold : .medium))
                        .foregroundColor(pageIndex == i ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .glassCapsule()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("\(pageIndex + 1)/\(max(1, settings.dashboardPages.count))")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
    }

    // MARK: - 横屏驾驶舱

    private var cockpit: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button { showConnection = true } label: { cockpitPill }
                    .buttonStyle(.plain)
                if obd.live.alarmMask != 0 && !obd.live.alarmText.isEmpty {
                    Text("⚠ " + obd.live.alarmText)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.88), in: Capsule())
                }
                Spacer()
                GlassIconButton(systemName: "stopwatch", label: "性能测试") { showPerf = true }
                GlassIconButton(systemName: "iphone.landscape", label: "HUD 模式") { showHUD = true }
                GlassIconButton(systemName: "rectangle.portrait", label: "退出驾驶舱") { cockpitDismissed = true }
                GlassIconButton(systemName: "gearshape", label: "设置") {
                    if obd.drivingLocked {
                        toast.show("行驶中为安全起见已锁定，请停车后操作")
                    } else {
                        showSettings = true
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            GeometryReader { geo in
                HStack(spacing: 8) {
                    VStack(spacing: 4) {
                        DialGaugeView(spec: Metrics.dial(for: "speed", live: obd.live, s: settings))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        HStack(spacing: 14) {
                            cockpitStat("转速", Metrics.value(for: "rpm", live: obd.live, s: settings), DS.metricColor(for: "rpm"))
                            cockpitStat("水温", Metrics.value(for: "coolant", live: obd.live, s: settings), DS.metricColor(for: "coolant"))
                            cockpitStat("电压", Metrics.value(for: "voltage", live: obd.live, s: settings), DS.metricColor(for: "voltage"))
                            cockpitStat("瞬时油耗", Metrics.value(for: "instant", live: obd.live, s: settings), DS.metricColor(for: "instant"))
                        }
                        .padding(.bottom, 6)
                    }
                    .padding(6)
                    .frame(width: geo.size.width * 0.54)
                    .glassCard(cornerRadius: DS.Radius.card)

                    VStack(spacing: 8) {
                        DialGaugeView(spec: Metrics.dial(for: "rpm", live: obd.live, s: settings))
                            .padding(4)
                            .frame(maxWidth: .infinity, maxHeight: geo.size.height * 0.50)
                            .glassCard(cornerRadius: DS.Radius.card)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            cockpitTile("水温 °C", "coolant")
                            cockpitTile("电压 V", "voltage")
                            cockpitTile("瞬时油耗", "instant")
                            cockpitTile("增压", "boost")
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
    }

    private var cockpitPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(obd.live.connected ? DS.accent : Color.orange)
                .frame(width: 8, height: 8)
            if obd.live.connected {
                Text(obd.live.device).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(Metrics.voltText(obd.live) + "V").font(.system(size: 11.5)).monospacedDigit().foregroundColor(.secondary)
            } else {
                Text(obd.live.connecting ? "连接中…" : "连接 OBD").font(.system(size: 12, weight: .semibold))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassCapsule()
    }

    private func cockpitStat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 5, height: 5)
                Text(label).font(.system(size: 10, weight: .medium)).foregroundColor(.secondary).lineLimit(1)
            }
            Text(value).font(DS.num(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    private func cockpitTile(_ label: String, _ key: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 10.5, weight: .medium)).foregroundColor(.secondary).lineLimit(1)
            Text(Metrics.value(for: key, live: obd.live, s: settings))
                .font(DS.num(22)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassCard(cornerRadius: 18)
    }

    // MARK: - 编辑操作

    private func resize(_ w: HomeWidget, page: Int) {
        guard settings.dashboardPages.indices.contains(page),
              let idx = settings.dashboardPages[page].items.firstIndex(of: w) else { return }
        settings.dashboardPages[page].items[idx].span = w.span >= 2 ? 1 : 2
    }

    private func remove(_ w: HomeWidget, page: Int) {
        guard settings.dashboardPages.indices.contains(page) else { return }
        settings.dashboardPages[page].items.removeAll { $0.id == w.id }
    }
}

// MARK: - 单个仪表盘分页

struct DashboardPageView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    let page: DashboardPage
    let editMode: Bool
    let onTapDial: (String) -> Void
    let onResize: (HomeWidget) -> Void
    let onRemove: (HomeWidget) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.gap) {
                ForEach(rows.indices, id: \.self) { ri in
                    HStack(spacing: DS.Space.gap) {
                        ForEach(rows[ri]) { w in
                            widgetView(w)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Space.page)
            .padding(.bottom, 16)
        }
    }

    private var rows: [[HomeWidget]] {
        var out: [[HomeWidget]] = []
        var cur: [HomeWidget] = []
        for w in page.items {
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

    @ViewBuilder
    private func widgetView(_ w: HomeWidget) -> some View {
        let info = WidgetCatalog.info(w.id)
        let key = WidgetCatalog.key(w.id)
        let isDial = info?.isDial ?? false
        let height: CGFloat = isDial ? (w.span >= 2 ? 205 : 148) : (w.span >= 2 ? 78 : 72)
        ZStack(alignment: .topTrailing) {
            if isDial {
                Button {
                    if !editMode { onTapDial(key) }
                } label: {
                    DialGaugeView(spec: Metrics.dial(for: key, live: obd.live, s: settings))
                        .padding(6)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .glassCard(cornerRadius: DS.Radius.card)
                }
                .buttonStyle(.plain)
                .disabled(editMode)
            } else {
                TileView(label: Metrics.tileLabel(for: key, s: settings),
                         value: Metrics.value(for: key, live: obd.live, s: settings),
                         big: w.span >= 2,
                         accent: DS.metricColor(for: key))
                    .frame(height: height)
            }
            if editMode {
                HStack(spacing: 4) {
                    Button {
                        onResize(w)
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                            .padding(8)
                            .glassCircle()
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("调整大小")
                    Button {
                        onRemove(w)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .padding(8)
                            .glassCircle()
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除组件")
                }
                .padding(6)
            }
        }
    }
}

// MARK: - 添加组件

struct WidgetPicker: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    let pageIndex: Int

    private var existing: [HomeWidget] {
        settings.dashboardPages.indices.contains(pageIndex) ? settings.dashboardPages[pageIndex].items : []
    }

    var body: some View {
        NavigationStack {
            List {
                Section("指针式组件") {
                    ForEach(WidgetCatalog.all.filter { info in info.isDial && !existing.contains { $0.id == info.id } }) { info in
                        addRow(info)
                    }
                }
                Section("数字组件") {
                    ForEach(WidgetCatalog.all.filter { info in !info.isDial && !existing.contains { $0.id == info.id } }) { info in
                        addRow(info)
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

    private func addRow(_ info: WidgetInfo) -> some View {
        Button {
            if settings.dashboardPages.indices.contains(pageIndex) {
                settings.dashboardPages[pageIndex].items.append(HomeWidget(id: info.id, span: info.defSpan))
            }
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
