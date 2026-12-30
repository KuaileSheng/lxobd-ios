import Foundation
import AudioToolbox

/// OBD 会话：BLE 连接 → ELM327 初始化 → 探测 PID → 轮询 → 衍生计算 / 行程记录 / 报警 / 熄火断开
@MainActor
final class ObdStore: ObservableObject {
    @Published var live = LiveData()
    @Published private(set) var logs: [String] = []

    let ble = BleManager()
    let settings: SettingsStore
    let trips: TripStore
    let location: LocationManager

    private var pollTask: Task<Void, Never>?
    private var wantConnected = false
    private var supportedPids: [String] = []
    private var pollPause = false
    private var lastDerivedAt = Date()
    private var lastSpeedForG: Double?
    private var gSmooth = 0.0
    private var harshState = 0
    private var alarmSince: [Date?] = Array(repeating: nil, count: 6)
    private var engineOffSince: Date?
    private var accelStartAt = Date()

    init(settings: SettingsStore, trips: TripStore, location: LocationManager) {
        self.settings = settings
        self.trips = trips
        self.location = location
        live.accelBest = settings.accelBest
        ble.onUnexpectedDisconnect = { [weak self] in
            Task { @MainActor in self?.handleUnexpectedDisconnect() }
        }
    }

    // MARK: - 连接

    func connect() {
        guard !live.connecting, !live.connected else { return }
        wantConnected = true
        live.connecting = true
        live.status = "扫描 BLE 设备…"
        live.device = "OBD"
        live.protocolName = ""
        live.protocolShort = ""
        live.dtc = nil
        live.vin = ""
        addLog("开始扫描 BLE 设备")
        ble.connect { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                switch result {
                case .failure(let err):
                    self.wantConnected = false
                    self.live.connecting = false
                    self.live.connected = false
                    self.live.status = "连接失败：" + err.localizedDescription
                    self.addLog("连接失败: " + err.localizedDescription)
                case .success(let name):
                    self.live.device = name
                    self.live.status = "初始化 ELM327…"
                    self.addLog("BLE 已连接 " + name)
                    self.pollTask?.cancel()
                    self.pollTask = Task { await self.sessionLoop() }
                }
            }
        }
    }

    func disconnect() {
        if live.connected || live.connecting { addLog("已断开连接") }
        disconnectInternal(status: "未连接")
    }

    private func disconnectInternal(status: String) {
        wantConnected = false
        pollTask?.cancel()
        pollTask = nil
        ble.disconnect()
        live.connected = false
        live.connecting = false
        live.status = status
        live.alarmMask = 0
        live.alarmText = ""
        alarmSince = Array(repeating: nil, count: 6)
        engineOffSince = nil
        lastSpeedForG = nil
        gSmooth = 0
        harshState = 0
        location.stop()
    }

    private func handleUnexpectedDisconnect() {
        wantConnected = false
        pollTask?.cancel()
        pollTask = nil
        live.connected = false
        live.connecting = false
        live.status = "连接已断开"
        live.alarmMask = 0
        live.alarmText = ""
        alarmSince = Array(repeating: nil, count: 6)
        engineOffSince = nil
        lastSpeedForG = nil
        gSmooth = 0
        harshState = 0
        location.stop()
        addLog("BLE 连接已断开")
    }

    // MARK: - 会话循环

    private func sessionLoop() async {
        // 1) ELM327 初始化
        do {
            _ = try await ble.command("ATZ", timeout: 3.0)
            try await Task.sleep(nanoseconds: 350_000_000)
            for c in ["ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"] {
                _ = try await ble.command(c, timeout: 2.0)
            }
            let dpn = try await ble.command("ATDPN", timeout: 2.0)
            let pn = PidParser.protocolName(dpn)
            live.protocolName = pn
            live.protocolShort = PidParser.protocolShort(dpn)
            addLog("协议 " + pn)
        } catch {
            live.connecting = false
            live.connected = false
            live.status = "ELM 初始化失败：" + error.localizedDescription
            addLog("ELM 初始化失败: " + error.localizedDescription)
            wantConnected = false
            ble.disconnect()
            return
        }

        // 2) 探测支持的 PID
        var bitmaps: [String: [UInt8]] = [:]
        for base in ["00", "20", "40"] {
            if let r = try? await ble.command("01" + base, timeout: 2.0),
               let b = PidParser.data(r, pid: base), b.count >= 4 {
                bitmaps[base] = Array(b.prefix(4))
            }
        }
        var found: [String] = []
        for pid in PidParser.candidates {
            let v = Int(pid, radix: 16) ?? 0
            let baseHex = v <= 0x20 ? "00" : (v <= 0x40 ? "20" : "40")
            if let bm = bitmaps[baseHex], let baseVal = Int(baseHex, radix: 16),
               PidParser.isSupported(bm, base: baseVal, pid: v) {
                found.append(pid)
            }
        }
        if found.isEmpty { found = ["0C", "0D", "05", "42", "11", "04"] }
        supportedPids = found
        live.pidCount = found.count
        addLog("支持 PID: " + found.joined(separator: " "))

        live.connected = true
        live.connecting = false
        live.status = "已连接"
        lastDerivedAt = Date()
        lastSpeedForG = nil
        if !live.tripActive {
            startTrip()
        } else {
            location.start()
        }
        if settings.autoReadDtc {
            Task { await self.readDtc() }
        }

        // 3) 轮询
        while !Task.isCancelled && wantConnected {
            let t0 = Date()
            for pid in pollList() {
                if Task.isCancelled || !wantConnected { break }
                while pollPause && wantConnected {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
                if Task.isCancelled || !wantConnected { break }
                if let resp = try? await ble.command("01" + pid, timeout: 1.5),
                   let d = PidParser.data(resp, pid: pid) {
                    PidParser.apply(pid: pid, data: d, to: &live)
                }
            }
            if !wantConnected { break }
            live.cycleMs = Int(Date().timeIntervalSince(t0) * 1000)
            tickDerived()
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
    }

    private func pollList() -> [String] {
        if settings.pollLite {
            let lite = ["0C", "0D", "05", "42", "11", "04"]
            let f = lite.filter { supportedPids.contains($0) }
            return f.isEmpty ? lite : f
        }
        return supportedPids
    }

    // MARK: - 衍生计算 / 行程 / 报警

    private func tickDerived() {
        let now = Date()
        let dt = min(2.0, max(0.05, now.timeIntervalSince(lastDerivedAt)))
        lastDerivedAt = now

        live.boostKpa = live.mapKpa >= 0 ? live.mapKpa - 101 : nil
        live.afr = live.lambda > 0 ? live.lambda * 14.7 : -1
        if live.fuelRateLh <= 0 && live.mafGs > 0 {
            live.fuelRateLh = live.mafGs * 3600 / 14.7 / 745
        }
        if live.speedKmh >= 5 && live.fuelRateLh > 0 {
            live.instantL100 = live.fuelRateLh / live.speedKmh * 100
        } else {
            live.instantL100 = -1
        }

        // 行程积分（发动机运行或车辆移动时计时）
        if live.tripActive && (live.rpm > 0 || live.speedKmh > 0) {
            live.tripSeconds += dt
            if live.speedKmh > live.tripMaxSpeed { live.tripMaxSpeed = live.speedKmh }
            if live.speedKmh > 0 {
                let distKm = live.speedKmh * dt / 3600
                live.tripKm += distKm
                if live.fuelRateLh > 0 { live.tripFuelL += live.fuelRateLh * dt / 3600 }
            }
            live.avgL100 = live.tripKm > 0.05 ? live.tripFuelL / live.tripKm * 100 : -1
        }

        // G 值 + 急加速 / 急刹车（带迟滞的上升沿计数）
        if let prev = lastSpeedForG, prev >= 0, live.speedKmh >= 0 {
            let dv = (live.speedKmh - prev) / 3.6
            var g = dv / dt / 9.81
            g = max(-2, min(2, g))
            gSmooth = gSmooth * 0.7 + g * 0.3
            live.gValue = gSmooth
            if live.tripActive && live.rpm > 0 {
                if gSmooth > 0.30 && harshState != 1 { live.harshAccel += 1; harshState = 1 }
                else if gSmooth < -0.32 && harshState != -1 { live.harshBrake += 1; harshState = -1 }
                else if harshState == 1 && gSmooth < 0.12 { harshState = 0 }
                else if harshState == -1 && gSmooth > -0.12 { harshState = 0 }
            }
        }
        lastSpeedForG = live.speedKmh

        // 0-100 计时
        if live.accelArmed {
            if !live.accelRunning && live.speedKmh >= 1 {
                live.accelRunning = true
                accelStartAt = now
            } else if live.accelRunning && live.speedKmh >= 100 {
                let t = now.timeIntervalSince(accelStartAt)
                live.accelTime = t
                if t > 1.5 && (live.accelBest <= 0 || t < live.accelBest) {
                    live.accelBest = t
                    settings.accelBest = t
                }
                live.accelRunning = false
                live.accelArmed = false
            } else if live.accelRunning && live.speedKmh == 0 && now.timeIntervalSince(accelStartAt) > 3 {
                live.accelRunning = false
            }
        }

        checkAlerts(now)
        checkEngineOff(now)
    }

    private func checkAlerts(_ now: Date) {
        let conds: [Bool] = [
            live.coolantC > -100 && live.coolantC >= settings.coolantHigh,
            live.voltageV > 0 && live.voltageV < settings.voltLow,
            live.voltageV > settings.voltHigh,
            settings.speedLimit > 0 && live.speedKmh > Double(settings.speedLimit),
            settings.rpmHigh > 0 && live.rpm > Double(settings.rpmHigh),
            (live.dtc?.count ?? 0) > 0
        ]
        let labels: [String] = [
            "水温过高 \(Int(live.coolantC.rounded()))°C",
            "电压过低 " + String(format: "%.1f", live.voltageV) + "V",
            "电压过高 " + String(format: "%.1f", live.voltageV) + "V",
            "超速 \(Int(live.speedKmh.rounded())) km/h",
            "转速过高 \(Int(live.rpm.rounded())) rpm",
            "发现故障码 \(live.dtc?.count ?? 0) 个"
        ]
        var mask = 0
        var parts: [String] = []
        for i in 0..<6 {
            if conds[i] {
                if alarmSince[i] == nil { alarmSince[i] = now }
                if let s = alarmSince[i], now.timeIntervalSince(s) >= 2.0 {
                    mask |= (1 << i)
                    parts.append(labels[i])
                }
            } else {
                alarmSince[i] = nil
            }
        }
        let wasAlarm = live.alarmMask != 0
        live.alarmMask = mask
        live.alarmText = parts.joined(separator: " · ")
        if !wasAlarm && mask != 0 && settings.beep {
            AudioServicesPlaySystemSound(1005)
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }

    private func checkEngineOff(_ now: Date) {
        guard settings.engineOffDisconnect else { engineOffSince = nil; return }
        let off = live.voltageV > 0 && live.voltageV < 13.0 && live.rpm <= 0 && live.speedKmh <= 0
        if !off { engineOffSince = nil; return }
        if engineOffSince == nil { engineOffSince = now }
        if let t = engineOffSince, now.timeIntervalSince(t) >= 300 {
            engineOffSince = nil
            addLog("熄火 5 分钟，自动断开")
            if live.tripActive && settings.autoTrip { endTrip() }
            disconnectInternal(status: "已熄火，自动断开")
        }
    }

    // MARK: - 行程控制

    func startTrip() {
        live.tripActive = true
        live.tripStart = Date()
        live.tripKm = 0
        live.tripSeconds = 0
        live.tripFuelL = 0
        live.tripMaxSpeed = 0
        live.harshAccel = 0
        live.harshBrake = 0
        live.avgL100 = -1
        harshState = 0
        location.resetTrack()
        location.start()
        addLog("新行程开始")
    }

    func endTrip() {
        guard live.tripActive else { return }
        live.tripActive = false
        if live.tripKm >= 0.05 {
            let pts = location.points
            let t = Trip(start: live.tripStart, dur: max(1, live.tripSeconds), km: live.tripKm,
                         fuelL: live.tripFuelL, maxSpeed: live.tripMaxSpeed,
                         harshAccel: live.harshAccel, harshBrake: live.harshBrake,
                         score: tripScoreNow(), points: pts)
            trips.add(t)
            addLog(String(format: "行程已保存: %.1f km / %.1f L/100km / 评分 %d", live.tripKm, t.avgL100, t.score))
        }
        location.stop()
    }

    private func tripScoreNow() -> Int {
        max(40, min(100, 100 - live.harshAccel * 8 - live.harshBrake * 12))
    }

    func newTrip() {
        if live.tripActive && live.tripKm >= 0.05 { endTrip() }
        startTrip()
    }

    func resetTrip() {
        live.tripKm = 0
        live.tripSeconds = 0
        live.tripFuelL = 0
        live.tripMaxSpeed = 0
        live.harshAccel = 0
        live.harshBrake = 0
        live.avgL100 = -1
        live.tripStart = Date()
        harshState = 0
        location.resetTrack()
        addLog("行程已清零")
    }

    func toggleAccel() {
        if live.accelArmed {
            live.accelArmed = false
            live.accelRunning = false
            live.accelTime = -1
        } else {
            live.accelArmed = true
            live.accelRunning = false
            live.accelTime = -1
        }
    }

    // MARK: - 诊断操作

    func readDtc() async {
        guard live.connected else { return }
        pollPause = true
        defer { pollPause = false }
        var d = DtcResult()
        if let r = try? await ble.command("03", timeout: 2.5) { d.stored = PidParser.parseDtcList(r, service: 0x43) }
        if let r = try? await ble.command("07", timeout: 2.5) { d.pending = PidParser.parseDtcList(r, service: 0x47) }
        if let r = try? await ble.command("0A", timeout: 2.5) { d.permanent = PidParser.parseDtcList(r, service: 0x4A) }
        live.dtc = d
        live.dtcReadAt = Date()
        addLog("读故障码: 存储 \(d.stored.count) 待定 \(d.pending.count) 永久 \(d.permanent.count)")
    }

    func clearDtc() async {
        guard live.connected else { return }
        pollPause = true
        defer { pollPause = false }
        if let r = try? await ble.command("04", timeout: 3.0) {
            let b = PidParser.hexBytes(r)
            if b.contains(0x44) {
                live.dtc = DtcResult()
                live.dtcReadAt = Date()
                addLog("清除故障码成功")
            } else {
                addLog("清除故障码失败")
            }
        }
    }

    func readVin() async {
        guard live.connected else { return }
        pollPause = true
        defer { pollPause = false }
        if let r = try? await ble.command("0902", timeout: 4.0) {
            let v = PidParser.parseVin(r)
            if !v.isEmpty {
                live.vin = v
                addLog("VIN: " + v)
            }
        }
    }

    // MARK: - 日志

    func addLog(_ msg: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        logs.insert(f.string(from: Date()) + " " + msg, at: 0)
        if logs.count > 300 { logs.removeLast(logs.count - 300) }
    }

    func exportLogText() -> String {
        var lines: [String] = []
        lines.append("LX OBD log (iOS)")
        lines.append("time: \(Date())")
        lines.append("device: \(live.device)")
        lines.append("protocol: \(live.protocolName)")
        lines.append("pids: \(supportedPids.joined(separator: " "))")
        lines.append("cycleMs: \(live.cycleMs)")
        lines.append("vin: \(live.vin)")
        lines.append("---- events ----")
        lines.append(contentsOf: logs.reversed())
        return lines.joined(separator: "\n")
    }
}
