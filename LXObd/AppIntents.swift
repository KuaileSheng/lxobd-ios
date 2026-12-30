import Foundation
import AppIntents

/// Siri 快捷指令（可在 CarPlay 中通过 Siri 语音调用）
struct TripStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "查询行程状态"
    static var description = IntentDescription("查询本次行程里程、时长与最近油耗")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var msg = "当前未连接 LX OBD"
        if let st = WidgetSharedStore.load() {
            if st.tripPhase == "recording" || st.tripPhase == "engineOffPending" {
                msg = String(format: "正在记录行程：%.1f 公里，时长 %d 分钟", st.tripKm, Int(st.tripSeconds / 60))
            } else if let t = st.lastTrip {
                msg = String(format: "最近行程 %.1f 公里，平均油耗 %.1f 升每百公里", t.km, t.avgL100)
            } else {
                msg = "暂无行程记录"
            }
        }
        return .result(dialog: "\(msg)")
    }
}

struct ReadDtcIntent: AppIntent {
    static var title: LocalizedStringResource = "读取故障码"
    static var description = IntentDescription("打开 LX OBD 读取车辆故障码")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        return .result()
    }
}

struct LXObdShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TripStatusIntent(),
                    phrases: ["用 \(.applicationName) 查询行程状态", "\(.applicationName) 本次行程"],
                    shortTitle: "行程状态",
                    systemImageName: "car.fill")
        AppShortcut(intent: ReadDtcIntent(),
                    phrases: ["用 \(.applicationName) 读取故障码"],
                    shortTitle: "读取故障码",
                    systemImageName: "wrench.and.screwdriver")
    }
}
