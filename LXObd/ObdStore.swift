import Foundation
import AudioToolbox
import UIKit
import Combine

/// OBD 会话：BLE 连接 → ELM327 初始化 → 探测 PID → 轮询 → 衍生计算 / 行程状态机 / 性能测试 / 报警 / 断线重连
@MainActor
final class ObdStore: ObservableObject {
    @Published var live = LiveData()
    @Published private(set) var logs: [String] = []
    @Published var trends: [String: [Double]] = [:]
    @Published private(set) var reconnecting = false
    // 数据记录（Data Logging）
    @Published var dataLogActive = false
    @Published var dataLogFileName = ""
    var dataLogURL: URL?
    var dataLogStartAt = Date()
    var dataLogLastAppend = Date.distantPast
    var dataLogRows = 0
    var dataLogHandle: FileHandle?
    // 电压历史
    @Published var voltageHistory: [VoltageSample] = []
    var voltageLastSaved = Date.distantPast
    // 自定义 PID
    @Published var customValues: [String: Double] = [:]
    @Published var customErrors: [String: String] = [:]
    var customFailCounts: [String: Int] = [:]
    var lastWidgetSync = Date.distantPast

    let ble = BleManager()
    let settings: SettingsStore
    let trips: TripStore
    let location: LocationManager

    var pollTask: Task<Void, Never>?
    var reconnectTask: Task<Void, Never>?
    var reconnectAttempts = 0
    var reconnectWindowStart: Date?
    let maxReconnectAttempts = 4
    let reconnectWindowSeconds: Double = 90
    var wantConnected = false
    /// 行驶中安全锁定（车速 > 5 km/h）
    var drivingLocked: Bool { live.speedKmh > 5 }
    var supportedPids: [String] = []
    var pollPause = false
    var lastDerivedAt = Date()
    var lastSpeedForG: Double?
    var gSmooth = 0.0
    var harshState = 0
    var alarmSince: [Date?] = Array(repeating: nil, count: 6)
    // 行程状态机（TripRecorder.swift）
    var autoStartArmed = true
    var ignitionOnSince: Date?
    var engineOffSince: Date?
    var engineOffDisconnectSince: Date?
    var lastSnapshotAt = Date.distantPast
    // 性能测试
    var accelStartAt = Date()
    var accelWaitStop = false
    var brakeStartAt = Date()
    var brakePrevSpeed = 0.0
    var brakeTimeoutAt: Date?
    private var bleCancellable: AnyCancellable?

    init(settings: SettingsStore, trips: TripStore, location: LocationManager) {
        self.settings = settings
        self.trips = trips
        self.location = location
        live.accelBest = settings.accelBest
        live.brakeBestM = settings.brakeBestBySpeed[String(settings.brakeStartSpeed)] ?? 0
        ble.onUnexpectedDisconnect = { [weak self] in
            Task { @MainActor in self?.handleUnexpectedDisconnect() }
        }
        // 转发 BleManager 的变化（设备列表 / 扫描状态 / 蓝牙状态）给界面
        bleCancellable = ble.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        restoreActiveTrip()
        loadVoltageHistory()
    }

    // MARK: - 连接

    /// 自动扫描并连接第一个匹配的 OBD 适配器
    func connect() {
        guard !live.connecting, !live.connected else { return }
        wantConnected = true
        reconnecting = false
        reconnectAttempts = 0
        reconnectWindowStart = nil
        live.connecting = true
        live.status = "扫描 BLE 设备…"
        live.device = "OBD"
        live.protocolName = ""
        live.protocolShort = ""
        live.dtc = nil
        live.vin = ""
        live.readiness = nil
        live.freezeFrame = nil
        addLog("开始扫描 BLE 设备")
        ble.autoConnect { [weak self] result in
            Task { @MainActor in self?.handleConnectResult(result) }
        }
    }

    /// 扫描设备列表（连接页）
    func scanDevices() {
        guard !live.connected, !live.connecting else { return }
        live.status = "扫描 BLE 设备…"
        ble.scan()
    }

    func stopScanDevices() {
        ble.stopScan()
        if !live.connected { live.status = "未连接" }
    }

    /// 连接扫描列表里选中的设备
    func connect(to device: BleManager.DiscoveredDevice) {
        guard !live.connected, !live.connecting else { return }
        wantConnected = true
        reconnecting = false
        reconnectAttempts = 0
        reconnectWindowStart = nil
        live.connecting = true
        live.status = "连接 \(device.name)…"
        live.device = device.name
        addLog("连接设备 " + device.name)
        ble.connect(device: device) { [weak self] result in
            Task { @MainActor in self?.handleConnectResult(result) }
        }
    }

    private func handleConnectResult(_ result: Result<String, Error>) {
        switch result {
        case .failure(let err):
            live.connecting = false
            live.connected = false
            if reconnecting && wantConnected {
                live.connecting = true
                live.status = "连接断开，正在重连…"
                let delays: [Double] = [3, 5, 8, 10]
                let idx = max(0, min(reconnectAttempts - 1, delays.count - 1))
                scheduleReconnect(after: delays[idx])
            } else {
                wantConnected = false
                live.status = "连接失败：" + err.localizedDescription
                addLog("连接失败: " + err.localizedDescription)
            }
        case .success(let name):
            live.device = name
            live.connecting = true
            live.status = "初始化 ELM327…"
            addLog("BLE 已连接 " + name)
            pollTask?.cancel()
            pollTask = Task { await self.sessionLoop() }
        }
    }

    private func beginReconnect() {
        reconnecting = true
        reconnectAttempts = 0
        reconnectWindowStart = Date()
        live.connecting = true
        live.status = "连接断开，正在重连…"
        scheduleReconnect(after: 2)
    }

    private func scheduleReconnect(after seconds: Double) {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            guard let self = self else { return }
            try? await Task.sleep(nanoseconds: UInt64(max(0.5, seconds) * 1_000_000_000))
            if Task.isCancelled { return }
            guard self.wantConnected, !self.live.connected, self.reconnecting else { return }
            if self.reconnectAttempts >= self.maxReconnectAttempts {
                self.reconnectExhausted()
                return
            }
            if let start = self.reconnectWindowStart, Date().timeIntervalSince(start) > self.reconnectWindowSeconds {
                self.reconnectExhausted()
                return
            }
            self.reconnectAttempts += 1
            self.live.status = "正在重连（\(self.reconnectAttempts)/\(self.maxReconnectAttempts)）…"
            self.ble.autoConnect { [weak self] result in
                Task { @MainActor in self?.handleConnectResult(result) }
            }
        }
    }

    private func reconnectExhausted() {
        reconnecting = false
        reconnectTask?.cancel(); reconnectTask = nil
        live.connecting = false
        live.connected = false
        live.status = "连接已断开"
        wantConnected = false
        addLog("重连失败，已放弃")
        if live.tripActive || live.tripPhase != .idle {
            finishTrip(reason: "连接中断")
        } else {
            location.stop()
        }
    }

    /// 用户手动断开：保存当前行程并停止重连
    func disconnect() {
        if live.connected || live.connecting { addLog("已断开连接") }
        wantConnected = false
        reconnecting = false
        reconnectTask?.cancel(); reconnectTask = nil
        reconnectAttempts = 0
        reconnectWindowStart = nil
        if live.tripActive || live.tripPhase != .idle { finishTrip(reason: "手动断开") }
        disconnectInternal(status: "未连接")
    }

    func disconnectInternal(status: String) {
        wantConnected = false
        reconnecting = false
        reconnectTask?.cancel(); reconnectTask = nil
        reconnectAttempts = 0
        reconnectWindowStart = nil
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
        engineOffDisconnectSince = nil
        lastSpeedForG = nil
        gSmooth = 0
        harshState = 0
        location.stop()
    }

    private func handleUnexpectedDisconnect() {
        pollTask?.cancel()
        pollTask = nil
        live.connected = false
        live.connecting = false
        live.alarmMask = 0
        live.alarmText = ""
        alarmSince = Array(repeating: nil, count: 6)
        engineOffDisconnectSince = nil
        if live.tripPhase != .engineOffPending {
            engineOffSince = nil
        }
        lastSpeedForG = nil
        gSmooth = 0
        harshState = 0
        addLog("BLE 连接意外断开")
        if settings.autoReconnect && wantConnected {
            beginReconnect()
        } else {
            wantConnected = false
            live.status = "连接已断开"
            if live.tripActive || live.tripPhase != .idle {
                finishTrip(reason: "连接断开")
            } else {
                location.stop()
            }
        }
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
            ble.disconnect()
            if settings.autoReconnect && wantConnected {
                if !reconnecting {
                    reconnecting = true
                    reconnectAttempts = 0
                    reconnectWindowStart = Date()
                }
                live.connecting = true
                live.status = "初始化失败，正在重连…"
                scheduleReconnect(after: 4)
            } else {
                wantConnected = false
            }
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
        reconnecting = false
        reconnectAttempts = 0
        reconnectWindowStart = nil
        notifySuccess()
        lastDerivedAt = Date()
        lastSpeedForG = nil
        if live.tripActive {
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
            if !Task.isCancelled && wantConnected && !pollPause && !live.accelArmed && !live.brakeArmed {
                for cp in settings.customPids where cp.enabled {
                    while pollPause && wantConnected {
                        try? await Task.sleep(nanoseconds: 60_000_000)
                    }
                    if Task.isCancelled || !wantConnected { break }
                    await readCustomPid(cp)
                }
            }
            if !wantConnected { break }
            live.cycleMs = Int(Date().timeIntervalSince(t0) * 1000)
            tickDerived()
            let perf = live.accelArmed || live.brakeArmed
            try? await Task.sleep(nanoseconds: perf ? 5_000_000 : 30_000_000)
        }
    }

    private func pollList() -> [String] {
        if live.accelArmed || live.brakeArmed {
            return supportedPids.contains("0D") ? ["0D"] : ["0D"]
        }
        if settings.pollLite {
            let lite = ["0C", "0D", "05", "42", "11", "04"]
            let f = lite.filter { supportedPids.contains($0) }
            return f.isEmpty ? lite : f
        }
        return supportedPids
    }

    // MARK: - 衍生计算 / 报警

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

        // G 值 + 急加速 / 急刹车（带迟滞的上升沿计数）
        if let prev = lastSpeedForG, prev >= 0, live.speedKmh >= 0 {
            let dv = (live.speedKmh - prev) / 3.6
            var g = dv / dt / 9.81
            g = max(-2, min(2, g))
            gSmooth = gSmooth * 0.7 + g * 0.3
            live.gValue = gSmooth
            if live.tripPhase == .recording && live.rpm > 0 {
                if gSmooth > 0.30 && harshState != 1 { live.harshAccel += 1; harshState = 1 }
                else if gSmooth < -0.32 && harshState != -1 { live.harshBrake += 1; harshState = -1 }
                else if harshState == 1 && gSmooth < 0.12 { harshState = 0 }
                else if harshState == -1 && gSmooth > -0.12 { harshState = 0 }
            }
        }
        lastSpeedForG = live.speedKmh

        tickTrip(now: now, dt: dt)
        tickAccel(now: now)
        tickBrake(now: now, dt: dt)
        recordTrends()
        checkAlerts(now)
        checkEngineOffDisconnect(now)
        tickDataLog(now: now)
        recordVoltageIfNeeded(now: now)
    }

    private func tickAccel(now: Date) {
        guard live.accelArmed else { return }
        if live.speedKmh < 0 { return }
        if accelWaitStop {
            if live.speedKmh <= 1 { accelWaitStop = false }
            return
        }
        if !live.accelRunning && live.speedKmh >= 1 && live.speedKmh < 100 {
            live.accelRunning = true
            accelStartAt = now
            live.accelElapsed = 0
        } else if live.accelRunning && live.speedKmh >= 100 {
            let t = now.timeIntervalSince(accelStartAt)
            live.accelTime = t
            live.accelElapsed = t
            if t > 1.5 && (live.accelBest <= 0 || t < live.accelBest) {
                live.accelBest = t
                settings.accelBest = t
                addLog(String(format: "0-100 最佳成绩 %.2fs", t))
            }
            notifySuccess()
            live.accelRunning = false
            live.accelArmed = false
        } else if live.accelRunning {
            live.accelElapsed = now.timeIntervalSince(accelStartAt)
            if live.speedKmh == 0 && live.accelElapsed > 3 {
                live.accelRunning = false
            }
        }
    }

    private func tickBrake(now: Date, dt: Double) {
        guard live.brakeArmed, live.speedKmh >= 0 else { return }
        let v = live.speedKmh
        let target = max(20, min(200, live.brakeTestSpeed > 0 ? live.brakeTestSpeed : Double(settings.brakeStartSpeed)))
        switch live.brakePhase {
        case 1:
            if v >= target {
                live.brakePhase = 2
                addLog("刹车测试就绪：已达 \(Int(target)) km/h，请全力制动")
            }
        case 2:
            if v < target - 2 {
                live.brakePhase = 3
                brakeStartAt = now
                live.brakeDistM = 0
                live.brakeTime = 0
                brakeTimeoutAt = now.addingTimeInterval(30)
            }
        case 3:
            let accelG = (v - brakePrevSpeed) / 3.6 / max(0.05, dt) / 9.81
            if accelG > 0.2 {
                addLog("刹车测试无效（中途加速）")
                stopBrake(keepResult: false)
                brakePrevSpeed = v
                return
            }
            let avg = max(0, (brakePrevSpeed + v) / 2)
            live.brakeDistM += avg / 3.6 * dt
            live.brakeTime = now.timeIntervalSince(brakeStartAt)
            if v <= 1 {
                let dist = live.brakeDistM
                let secs = live.brakeTime
                if dist > 3 {
                    let key = String(Int(target))
                    let old = settings.brakeBestBySpeed[key] ?? 0
                    if old <= 0 || dist < old {
                        var dict = settings.brakeBestBySpeed
                        dict[key] = dist
                        settings.brakeBestBySpeed = dict
                        addLog(String(format: "%d-0 刹车距离最佳 %.1f m（%.2fs）", Int(target), dist, secs))
                    }
                    if Int(target) == settings.brakeStartSpeed {
                        live.brakeBestM = settings.brakeBestBySpeed[key] ?? dist
                    }
                }
                notifySuccess()
                stopBrake(keepResult: true)
            } else if let t = brakeTimeoutAt, now > t {
                addLog("刹车测试超时，已取消")
                stopBrake(keepResult: false)
            }
        default:
            break
        }
        brakePrevSpeed = v
    }

    func toggleAccel() {
        if live.accelArmed {
            live.accelArmed = false
            live.accelRunning = false
            live.accelTime = -1
            live.accelElapsed = 0
            accelWaitStop = false
        } else {
            live.accelArmed = true
            live.accelRunning = false
            live.accelTime = -1
            live.accelElapsed = 0
            accelWaitStop = live.speedKmh > 2
        }
    }

    func toggleBrake() {
        if live.brakeArmed {
            stopBrake(keepResult: false)
            return
        }
        let target = Double(max(20, min(200, settings.brakeStartSpeed)))
        live.brakeTestSpeed = target
        live.brakeArmed = true
        live.brakePhase = 1
        live.brakeDistM = 0
        live.brakeTime = -1
        live.brakeBestM = settings.brakeBestBySpeed[String(Int(target))] ?? 0
        brakePrevSpeed = max(0, live.speedKmh)
        addLog("刹车距离测试（\(Int(target))-0）：请加速到 \(Int(target)) km/h 以上")
    }

    private func stopBrake(keepResult: Bool) {
        live.brakeArmed = false
        live.brakePhase = 0
        brakeTimeoutAt = nil
        if !keepResult {
            live.brakeDistM = 0
            live.brakeTime = -1
        }
    }

    func resetBest() {
        live.accelBest = 0
        live.brakeBestM = 0
        live.accelTime = -1
        live.brakeTime = -1
        live.brakeDistM = 0
        settings.accelBest = 0
        settings.brakeBestBySpeed = [:]
        addLog("已清除最佳成绩")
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

    private func recordTrends() {
        var pairs: [(String, Double?)] = []
        pairs.append(("coolant", live.coolantC == -127 ? nil : live.coolantC))
        pairs.append(("oil", live.oilC == -127 ? nil : live.oilC))
        pairs.append(("iat", live.intakeC == -127 ? nil : live.intakeC))
        pairs.append(("ambient", live.ambientC == -127 ? nil : live.ambientC))
        pairs.append(("voltage", live.voltageV > 0 ? live.voltageV : nil))
        pairs.append(("fuel", live.fuelPct >= 0 ? live.fuelPct : nil))
        pairs.append(("boost", live.boostKpa))
        pairs.append(("map", live.mapKpa >= 0 ? live.mapKpa : nil))
        pairs.append(("maf", live.mafGs >= 0 ? live.mafGs : nil))
        pairs.append(("throttle", live.throttlePct >= 0 ? live.throttlePct : nil))
        pairs.append(("load", live.loadPct >= 0 ? live.loadPct : nil))
        pairs.append(("timing", live.timingDeg != -1000 ? live.timingDeg : nil))
        pairs.append(("lam", live.lambda > 0 ? live.lambda : nil))
        pairs.append(("afr", live.afr > 0 ? live.afr : nil))
        pairs.append(("fuelRate", live.fuelRateLh > 0 ? live.fuelRateLh : nil))
        pairs.append(("distClear", live.distSinceClearKm >= 0 ? live.distSinceClearKm : nil))
        pairs.append(("stft", live.stftPct != -1000 ? live.stftPct : nil))
        pairs.append(("ltft", live.ltftPct != -1000 ? live.ltftPct : nil))
        pairs.append(("runtime", live.runtimeS >= 0 ? live.runtimeS : nil))
        pairs.append(("instant", live.instantL100 > 0 ? live.instantL100 : nil))
        pairs.append(("speed", live.speedKmh >= 0 ? live.speedKmh : nil))
        pairs.append(("rpm", live.rpm >= 0 ? live.rpm : nil))
        var copy = trends
        var changed = false
        for (k, v) in pairs {
            guard let val = v, val.isFinite else { continue }
            var arr = copy[k] ?? []
            arr.append(val)
            if arr.count > 60 { arr.removeFirst(arr.count - 60) }
            copy[k] = arr
            changed = true
        }
        if changed { trends = copy }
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

        // 就绪状态（Mode 01 PID 01）
        if let r = try? await ble.command("0101", timeout: 2.5), let st = PidParser.parseReadiness(r) {
            live.readiness = st
            let readyN = st.items.filter { $0.ready }.count
            addLog("就绪状态: \(readyN)/\(st.items.count) 就绪, MIL \(st.milOn ? "亮" : "灭")")
        }

        // 冻结帧（有存储故障码时）
        if d.stored.isEmpty {
            live.freezeFrame = nil
        } else {
            await readFreezeFrameLocked()
        }
    }

    func readFreezeFrame() async {
        guard live.connected else { return }
        pollPause = true
        defer { pollPause = false }
        await readFreezeFrameLocked()
    }

    private func readFreezeFrameLocked() async {
        guard let r0 = try? await ble.command("020200", timeout: 2.5),
              let code = PidParser.parseMode2Dtc(r0) else {
            live.freezeFrame = nil
            addLog("无冻结帧数据")
            return
        }
        var ff = FreezeFrame()
        ff.dtc = code
        if let r = try? await ble.command("020400", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "04"), d.count >= 1 {
            ff.loadPct = Double(d[0]) * 100 / 255
        }
        if let r = try? await ble.command("020500", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "05"), d.count >= 1 {
            ff.coolantC = Double(d[0]) - 40
        }
        if let r = try? await ble.command("020B00", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "0B"), d.count >= 1 {
            ff.mapKpa = Double(d[0])
        }
        if let r = try? await ble.command("020C00", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "0C"), d.count >= 2 {
            ff.rpm = Double(Int(d[0]) << 8 | Int(d[1])) / 4
        }
        if let r = try? await ble.command("020D00", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "0D"), d.count >= 1 {
            ff.speedKmh = Double(d[0])
        }
        if let r = try? await ble.command("021000", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "10"), d.count >= 2 {
            ff.mafGs = Double(Int(d[0]) << 8 | Int(d[1])) / 100
        }
        if let r = try? await ble.command("021100", timeout: 2.0), let d = PidParser.dataMode2(r, pid: "11"), d.count >= 1 {
            ff.throttlePct = Double(d[0]) * 100 / 255
        }
        live.freezeFrame = ff
        addLog("冻结帧: \(code)")
    }

    func clearDtc() async {
        guard live.connected else { return }
        pollPause = true
        defer { pollPause = false }
        if let r = try? await ble.command("04", timeout: 3.0) {
            let b = PidParser.hexBytes(r)
            if b.contains(0x44) {
                live.dtc = DtcResult()
                live.freezeFrame = nil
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

    /// 有意义节点的触觉反馈（连接成功 / 行程保存 / 测试完成）
    func notifySuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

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
