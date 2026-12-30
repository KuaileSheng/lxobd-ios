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

    var avgL100: Double { km > 0.05 ? fuelL / km * 100 : 0 }
    var avgSpeed: Double { dur > 0 ? km / (dur / 3600) : 0 }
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
    var gValue = 0.0
    var harshAccel = 0
    var harshBrake = 0
    var accelArmed = false
    var accelRunning = false
    var accelTime = -1.0
    var accelBest = 0.0
    // 诊断
    var dtc: DtcResult? = nil
    var dtcReadAt: Date? = nil
    var vin = ""
    // 报警
    var alarmMask = 0
    var alarmText = ""
}
