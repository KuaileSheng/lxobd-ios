import SwiftUI

/// 数据记录文件列表
struct DataLogView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    @State private var files: [DataLogFile] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("状态")
                        Spacer()
                        Text(obd.dataLogActive ? "记录中 · \(obd.dataLogRows) 行" : "未记录")
                            .foregroundColor(obd.dataLogActive ? DS.accent : .secondary)
                    }
                    if obd.dataLogActive {
                        Text(obd.dataLogFileName).font(.caption).foregroundColor(.secondary)
                    }
                    Button(obd.dataLogActive ? "停止数据记录" : "开始数据记录") {
                        if obd.dataLogActive {
                            obd.stopDataLog()
                            toast.show("已停止数据记录")
                        } else {
                            obd.startDataLog()
                            if obd.dataLogActive {
                                toast.show("已开始数据记录")
                            } else {
                                toast.show("无法开始：性能测试中或文件创建失败")
                            }
                        }
                        files = obd.dataLogFiles()
                    }
                } footer: {
                    Text("每秒记录一行已支持 PID 数据（CSV），最长 30 分钟 / 5 万行；记录期间不能进行性能测试。")
                }

                Section("记录文件") {
                    if files.isEmpty {
                        Text("暂无记录文件").foregroundColor(.secondary)
                    }
                    ForEach(files) { f in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                Text("\(Metrics.dayLabel(f.date)) · \(ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            ShareLink(item: f.url) {
                                Image(systemName: "square.and.arrow.up")
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("分享 \(f.name)")
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                obd.deleteDataLog(f.url)
                                files = obd.dataLogFiles()
                                toast.show("已删除记录文件")
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("数据记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .onAppear { files = obd.dataLogFiles() }
        }
    }
}
