import Foundation

struct TripPoint: Codable, Identifiable {
    var id = UUID()
    var lat: Double
    var lon: Double
    var v: Double      // km/h（GPS 速度，无效时用 0）
    var t: Double      // unix timestamp
}

struct Trip: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var dur: Double        // seconds
    var km: Double
    var fuelL: Double
    var maxSpeed: Double
    var harshAccel: Int
    var harshBrake: Int
    var score: Int
    var points: [TripPoint]
    var end: Date? = nil
    var name: String? = nil
    var startPlace: String? = nil
    var endPlace: String? = nil

    var avgL100: Double { km > 0.05 ? fuelL / km * 100 : 0 }
    var avgSpeed: Double { dur > 0 ? km / (dur / 3600) : 0 }
    var endDate: Date { end ?? start.addingTimeInterval(dur) }
}

struct FuelRecord: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var odo: Double
    var liters: Double
    var price: Double
}

struct FuelCalc: Identifiable {
    let rec: FuelRecord
    let l100: Double?
    var id: UUID { rec.id }
}

struct DtcResult: Codable, Equatable {
    var stored: [String] = []
    var pending: [String] = []
    var permanent: [String] = []
    var count: Int { stored.count }
}

struct HomeWidget: Codable, Identifiable, Equatable {
    var id: String
    var span: Int
}

/// 仪表盘分页（每页一套组件）
struct DashboardPage: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var items: [HomeWidget]
}

/// 自动行程状态机
enum TripPhase: String, Equatable {
    case idle          // 待命：等待点火
    case recording     // 记录中
    case engineOffPending  // 已熄火：等待结束确认
}

struct ReadinessItem: Identifiable {
    let id: String
    let name: String
    let ready: Bool
}

struct ReadinessStatus {
    var milOn: Bool = false
    var dtcCount: Int = 0
    var items: [ReadinessItem] = []
    var date: Date = Date()
}

struct FreezeFrame {
    var dtc: String = ""
    var loadPct: Double? = nil
    var coolantC: Double? = nil
    var mapKpa: Double? = nil
    var rpm: Double? = nil
    var speedKmh: Double? = nil
    var mafGs: Double? = nil
    var throttlePct: Double? = nil
}

/// 电压采样（电压/充电健康）
struct VoltageSample: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var voltage: Double
    var engineOn: Bool
}

/// 自定义 PID（精简版）
struct CustomPid: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var shortName: String
    var mode: String        // "01" 或 "22"
    var pid: String
    var byteIndex: Int = 0
    var byteCount: Int = 1  // 1 / 2 / 4
    var signed: Bool = false
    var scale: Double = 1
    var offset: Double = 0
    var unit: String = ""
    var minValue: Double = 0
    var maxValue: Double = 100
    var redZoneHigh: Double? = nil
    var enabled: Bool = true
}

struct LiveData {
    // 连接
    var connected = false
    var connecting = false
    var status = "未连接"
    var device = "OBD"
    var protocolName = ""
    var protocolShort = ""
    var cycleMs = 0
    var pidCount = 0
    // OBD 原始值
    var rpm = -1.0
    var speedKmh = -1.0
    var coolantC = -127.0
    var intakeC = -127.0
    var loadPct = -1.0
    var throttlePct = -1.0
    var fuelPct = -1.0
    var stftPct = -1000.0
    var ltftPct = -1000.0
    var oilC = -127.0
    var timingDeg = -1000.0
    var mapKpa = -1.0
    var runtimeS = -1.0
    var distSinceClearKm = -1.0
    var ambientC = -127.0
    var voltageV = -1.0
    var mafGs = -1.0
    var lambda = -1.0
    var fuelRateLh = -1.0
    var baroKpa = -1.0
    // 衍生
    var boostKpa: Double? = nil
    var afr = -1.0
    var instantL100 = -1.0
    var avgL100 = -1.0
    var tripKm = 0.0
    var tripSeconds = 0.0
    var tripFuelL = 0.0
    var tripMaxSpeed = 0.0
    var tripActive = false
    var tripStart = Date()
    var tripPhase: TripPhase = .idle
    var engineOffElapsed = 0.0
    var gValue = 0.0
    var harshAccel = 0
    var harshBrake = 0
    // 0-100 加速测试
    var accelArmed = false
    var accelRunning = false
    var accelTime = -1.0
    var accelBest = 0.0
    var accelElapsed = 0.0
    // 100-0 刹车距离测试
    var brakeArmed = false
    var brakePhase = 0        // 0 未开始 / 1 等待加速到目标速度 / 2 已超过目标就绪 / 3 制动测量中
    var brakeDistM = 0.0
    var brakeTime = -1.0
    var brakeBestM = 0.0
    var brakeTestSpeed = 100.0
    // 诊断
    var dtc: DtcResult? = nil
    var dtcReadAt: Date? = nil
    var vin = ""
    var readiness: ReadinessStatus? = nil
    var freezeFrame: FreezeFrame? = nil
    // 报警
    var alarmMask = 0
    var alarmText = ""
}
