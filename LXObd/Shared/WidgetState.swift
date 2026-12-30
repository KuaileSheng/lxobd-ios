import Foundation

struct WidgetTripSummary: Codable, Equatable {
    var name: String?
    var start: Date
    var km: Double
    var dur: Double
    var avgL100: Double
    var score: Int
}

struct WidgetState: Codable, Equatable {
    var updatedAt: Date = Date()
    var connected: Bool = false
    var tripPhase: String = "idle"      // idle / recording / engineOffPending
    var tripKm: Double = 0
    var tripSeconds: Double = 0
    var avgL100: Double = 0
    var voltage: Double = 0
    var lastTrip: WidgetTripSummary? = nil
    var monthKm: Double = 0
    var monthCost: Double = 0
    var monthAvgL100: Double = 0
    var fuelPrice: Double = 0
}

/// App 与 Widget Extension 共享快照（App Group）：
/// group.com.lx04.obd/Library/widget-state.json
enum WidgetSharedStore {
    static let appGroup = "group.com.lx04.obd"
    static let fileName = "widget-state.json"

    static func stateURL() -> URL? {
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return nil }
        return base.appendingPathComponent(fileName)
    }

    static func load() -> WidgetState? {
        guard let url = stateURL(), let d = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetState.self, from: d)
    }

    static func save(_ s: WidgetState) {
        guard let url = stateURL(), let d = try? JSONEncoder().encode(s) else { return }
        try? d.write(to: url, options: .atomic)
    }
}
