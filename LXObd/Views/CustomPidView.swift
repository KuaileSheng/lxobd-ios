import SwiftUI

/// 自定义 PID 列表
struct CustomPidView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    @State private var editingPid: CustomPid?
    @State private var showEditor = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if settings.customPids.isEmpty {
                        Text("暂无自定义 PID").foregroundColor(.secondary)
                    }
                    ForEach(settings.customPids) { cp in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cp.name).font(.system(size: 15, weight: .medium))
                                Text("Mode \(cp.mode) · PID \(cp.pid) · 字节[\(cp.byteIndex),\(cp.byteCount)] · ×\(fmtNum(cp.scale)) +\(fmtNum(cp.offset)) \(cp.unit)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                                if let err = obd.customErrors[cp.id] {
                                    Text(err).font(.caption).foregroundColor(.orange)
                                } else if let v = obd.customValues[cp.id] {
                                    Text(String(format: "当前值：%.2f %@", v, cp.unit)).font(.caption).foregroundColor(DS.accent)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(get: { cp.enabled }, set: { newVal in
                                if let idx = settings.customPids.firstIndex(where: { $0.id == cp.id }) {
                                    settings.customPids[idx].enabled = newVal
                                }
                            }))
                            .labelsHidden()
                            .accessibilityLabel("启用 \(cp.name)")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingPid = cp
                            showEditor = true
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                settings.customPids.removeAll { $0.id == cp.id }
                                toast.show("已删除自定义 PID")
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                } footer: {
                    Text("公式：value = raw × a + b（大端字节序）。连接后每周期读取一次；连续失败 3 次自动停用。Mode 22 需 ECU 支持（部分车型需指定 ECU 头，本版本未提供）。")
                }

                Section {
                    Button {
                        editingPid = nil
                        showEditor = true
                    } label: {
                        Label("添加自定义 PID", systemImage: "plus")
                    }
                }
            }
            .navigationTitle("自定义 PID")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .sheet(isPresented: $showEditor) {
                CustomPidEditorView(existing: editingPid)
            }
        }
    }

    private func fmtNum(_ v: Double) -> String {
        if v == v.rounded() { return String(Int(v)) }
        return String(format: "%.3g", v)
    }
}

struct CustomPidEditorView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    let existing: CustomPid?

    @State private var name: String
    @State private var shortName: String
    @State private var mode: String
    @State private var pid: String
    @State private var byteIndex: Int
    @State private var byteCount: Int
    @State private var signed: Bool
    @State private var scaleText: String
    @State private var offsetText: String
    @State private var unit: String
    @State private var enabled: Bool
    @State private var testResult = ""
    @State private var errorMsg = ""

    init(existing: CustomPid?) {
        self.existing = existing
        if let c = existing {
            _name = State(initialValue: c.name)
            _shortName = State(initialValue: c.shortName)
            _mode = State(initialValue: c.mode)
            _pid = State(initialValue: c.pid)
            _byteIndex = State(initialValue: c.byteIndex)
            _byteCount = State(initialValue: c.byteCount)
            _signed = State(initialValue: c.signed)
            _scaleText = State(initialValue: String(format: "%.4g", c.scale))
            _offsetText = State(initialValue: String(format: "%.4g", c.offset))
            _unit = State(initialValue: c.unit)
            _enabled = State(initialValue: c.enabled)
        } else {
            _name = State(initialValue: "")
            _shortName = State(initialValue: "")
            _mode = State(initialValue: "01")
            _pid = State(initialValue: "")
            _byteIndex = State(initialValue: 0)
            _byteCount = State(initialValue: 1)
            _signed = State(initialValue: false)
            _scaleText = State(initialValue: "1")
            _offsetText = State(initialValue: "0")
            _unit = State(initialValue: "")
            _enabled = State(initialValue: true)
        }
    }

    private var isEdit: Bool { existing != nil }

    private var draft: CustomPid? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = pid.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !n.isEmpty, !p.isEmpty, p.allSatisfy({ $0.isHexDigit }), p.count >= 2, p.count % 2 == 0 else { return nil }
        guard let sc = Double(scaleText), let of = Double(offsetText), sc.isFinite, of.isFinite else { return nil }
        var c = existing ?? CustomPid(name: n, shortName: shortName, mode: mode, pid: p)
        c.name = n
        c.shortName = shortName.isEmpty ? n : shortName
        c.mode = mode
        c.pid = p
        c.byteIndex = max(0, byteIndex)
        c.byteCount = byteCount
        c.signed = signed
        c.scale = sc
        c.offset = of
        c.unit = unit
        c.enabled = enabled
        return c
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("名称（如 变速箱油温）", text: $name)
                    TextField("短名称（仪表显示）", text: $shortName)
                    Picker("模式", selection: $mode) {
                        Text("Mode 01（标准 OBD）").tag("01")
                        Text("Mode 22（UDS，部分 ECU）").tag("22")
                    }
                    TextField("PID（十六进制，如 0C 或 F40D）", text: $pid)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Toggle("启用轮询", isOn: $enabled)
                }
                Section("公式解析（value = raw × a + b）") {
                    Stepper("数据起始字节：\(byteIndex)", value: $byteIndex, in: 0...7)
                    Picker("字节长度", selection: $byteCount) {
                        Text("1 字节").tag(1)
                        Text("2 字节").tag(2)
                        Text("4 字节").tag(4)
                    }
                    Toggle("有符号数", isOn: $signed)
                    HStack {
                        Text("系数 a")
                        TextField("1", text: $scaleText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("偏移 b")
                        TextField("0", text: $offsetText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("单位")
                        TextField("如 °C / bar / %", text: $unit).multilineTextAlignment(.trailing)
                    }
                }
                Section("测试") {
                    Button {
                        Task { await testRead() }
                    } label: {
                        Label("测试读取", systemImage: "waveform.path.ecg")
                    }
                    .disabled(!obd.live.connected || draft == nil)
                    if !testResult.isEmpty {
                        Text(testResult)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !errorMsg.isEmpty {
                        Text(errorMsg).font(.footnote).foregroundColor(.red)
                    }
                    Text("测试读取需要已连接 OBD；请确认 PID 与公式与车辆 ECU 匹配。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(isEdit ? "编辑自定义 PID" : "添加自定义 PID")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { save() } }
            }
        }
    }

    private func testRead() async {
        guard let c = draft else { errorMsg = "请先填写有效的名称、PID 与公式"; return }
        errorMsg = ""
        testResult = "读取中…"
        testResult = await obd.testCustomPid(c)
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = pid.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !n.isEmpty else { errorMsg = "请输入名称"; return }
        guard !p.isEmpty, p.allSatisfy({ $0.isHexDigit }), p.count >= 2, p.count % 2 == 0 else { errorMsg = "PID 需为偶数位十六进制，如 0C 或 F40D"; return }
        guard let sc = Double(scaleText), let of = Double(offsetText), sc.isFinite, of.isFinite else { errorMsg = "系数/偏移需为有效数字"; return }
        guard let c = draft else { errorMsg = "输入无效"; return }
        var final = c
        final.scale = sc
        final.offset = of
        if isEdit, let idx = settings.customPids.firstIndex(where: { $0.id == final.id }) {
            settings.customPids[idx] = final
            toast.show("已更新自定义 PID")
        } else {
            var newPid = final
            newPid.id = UUID().uuidString
            settings.customPids.append(newPid)
            toast.show("已添加自定义 PID")
        }
        dismiss()
    }
}
