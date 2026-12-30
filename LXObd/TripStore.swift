import Foundation

/// 进行中行程的快照（App 被杀/重启后恢复用）
struct TripSnapshot: Codable {
    var start: Date
    var km: Double
    var seconds: Double
    var fuelL: Double
    var maxSpeed: Double
    var harshAccel: Int
    var harshBrake: Int
    var points: [TripPoint]
    var savedAt: Date
}

/// 历史行程 + 加油记录（JSON 文件持久化在 Application Support/LXObd）
final class TripStore: ObservableObject {
    @Published var trips: [Trip] = []
    @Published var fuel: [FuelRecord] = []

    private let dir: URL
    private var tripsURL: URL { dir.appendingPathComponent("trips.json") }
    private var fuelURL: URL { dir.appendingPathComponent("fuel.json") }
    private var activeURL: URL { dir.appendingPathComponent("activeTrip.json") }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        dir = base.appendingPathComponent("LXObd", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        load()
    }

    private func load() {
        let dec = JSONDecoder()
        if let d = try? Data(contentsOf: tripsURL), let t = try? dec.decode([Trip].self, from: d) {
            trips = t
        }
        if let d = try? Data(contentsOf: fuelURL), let f = try? dec.decode([FuelRecord].self, from: d) {
            fuel = f
        }
    }

    private func saveTrips() {
        if let d = try? JSONEncoder().encode(trips) { try? d.write(to: tripsURL, options: .atomic) }
    }

    private func saveFuel() {
        if let d = try? JSONEncoder().encode(fuel) { try? d.write(to: fuelURL, options: .atomic) }
    }

    func add(_ t: Trip) {
        trips.insert(t, at: 0)
        saveTrips()
    }

    func removeTrip(_ t: Trip) {
        trips.removeAll { $0.id == t.id }
        saveTrips()
    }

    var lastOdo: Double { fuel.map { $0.odo }.max() ?? 0 }

    /// 按里程表升序，计算每次加油区间的实测油耗
    func fuelCalcs() -> [FuelCalc] {
        let asc = fuel.sorted { $0.odo < $1.odo }
        var out: [FuelCalc] = []
        for (i, f) in asc.enumerated() {
            var l100: Double? = nil
            if i > 0 {
                let prev = asc[i - 1]
                if f.odo > prev.odo { l100 = f.liters / (f.odo - prev.odo) * 100 }
            }
            out.append(FuelCalc(rec: f, l100: l100))
        }
        return out
    }

    @discardableResult
    func addFuel(odo: Double, cost: Double, price: Double) -> Bool {
        guard odo > lastOdo, cost > 0, price > 0 else { return false }
        let liters = (cost / price * 100).rounded() / 100
        fuel.append(FuelRecord(date: Date(), odo: odo, liters: liters, price: (price * 100).rounded() / 100))
        saveFuel()
        return true
    }

    // MARK: - 进行中行程快照

    func saveActive(_ s: TripSnapshot) {
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: activeURL, options: .atomic) }
    }

    func loadActive() -> TripSnapshot? {
        guard let d = try? Data(contentsOf: activeURL) else { return nil }
        return try? JSONDecoder().decode(TripSnapshot.self, from: d)
    }

    func clearActive() {
        try? FileManager.default.removeItem(at: activeURL)
    }
}
