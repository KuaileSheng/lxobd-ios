import Foundation

/// 行程自动记录状态机（extension of ObdStore）：
/// 点火自动开始 → 行驶中积分 → 熄火后等待确认自动结束保存 → 异常断线自动重连续录 → 杀 App 后快照恢复
extension ObdStore {
    /// 发动机运行 / 车辆移动判定
    var engineRunning: Bool {
        live.rpm >= 500 || live.speedKmh >= 3 || live.voltageV >= settings.engineOnVoltage
    }

    /// 熄火判定：点火关闭（电压低于阈值）、转速 0、车速 0
    var engineOffCondition: Bool {
        live.connected && live.voltageV > 0 && live.voltageV < settings.engineOffVoltage
            && live.rpm >= 0 && live.rpm <= 0
            && live.speedKmh >= 0 && live.speedKmh <= 0
    }

    func tickTrip(now: Date, dt: Double) {
        switch live.tripPhase {
        case .idle:
            live.engineOffElapsed = 0
            live.tripActive = false
            if !engineRunning { autoStartArmed = true }
            guard settings.autoTrip, autoStartArmed, live.connected else {
                ignitionOnSince = nil
                return
            }
            if engineRunning {
                if ignitionOnSince == nil { ignitionOnSince = now }
                if let t = ignitionOnSince, now.timeIntervalSince(t) >= 2.0 {
                    ignitionOnSince = nil
                    startTrip()
                }
            } else {
                ignitionOnSince = nil
            }

        case .recording:
            live.tripActive = true
            if live.rpm > 0 || live.speedKmh > 0 {
                live.tripSeconds += dt
                if live.speedKmh > live.tripMaxSpeed { live.tripMaxSpeed = live.speedKmh }
                if live.speedKmh > 0 {
                    let distKm = live.speedKmh * dt / 3600
                    live.tripKm += distKm
                    if live.fuelRateLh > 0 { live.tripFuelL += live.fuelRateLh * dt / 3600 }
                }
                live.avgL100 = live.tripKm > 0.05 ? live.tripFuelL / live.tripKm * 100 : -1
            }
            if engineOffCondition {
                if engineOffSince == nil {
                    engineOffSince = now
                    live.tripPhase = .engineOffPending
                    live.engineOffElapsed = 0
                    location.stop()
                    addLog("检测到熄火，等待 \(Int(settings.engineOffEndDelay)) 秒后自动结束行程")
                }
            } else {
                engineOffSince = nil
                live.engineOffElapsed = 0
            }
            persistSnapshotIfNeeded(now: now)

        case .engineOffPending:
            live.tripActive = true
            if engineOffCondition {
                guard let s = engineOffSince else { engineOffSince = now; return }
                let elapsed = now.timeIntervalSince(s)
                live.engineOffElapsed = elapsed
                if elapsed >= settings.engineOffEndDelay {
                    engineOffSince = nil
                    finishTrip(reason: "熄火自动结束")
                }
            } else {
                // 重新点火 / 车辆移动：继续原行程
                engineOffSince = nil
                live.engineOffElapsed = 0
                live.tripPhase = .recording
                addLog("重新检测到发动机运行，继续当前行程")
                location.start()
            }
        }
        syncWidgetState(now: now)
        if #available(iOS 16.2, *) {
            updateLiveActivity(force: false)
        }
    }

    @available(iOS 16.2, *)
    func updateLiveActivity(force: Bool = false) {
        let remaining = live.tripPhase == .engineOffPending
            ? max(0, Int(settings.engineOffEndDelay - live.engineOffElapsed)) : 0
        TripLiveActivityManager.shared.update(km: live.tripKm, seconds: live.tripSeconds,
                                             avgL100: live.avgL100, voltage: live.voltageV,
                                             phase: live.tripPhase, engineOffRemaining: remaining,
                                             force: force)
    }

    // MARK: - 行程控制

    func startTrip() {
        live.tripPhase = .recording
        live.tripActive = true
        live.tripStart = Date()
        live.tripKm = 0
        live.tripSeconds = 0
        live.tripFuelL = 0
        live.tripMaxSpeed = 0
        live.harshAccel = 0
        live.harshBrake = 0
        live.avgL100 = -1
        live.engineOffElapsed = 0
        harshState = 0
        engineOffSince = nil
        autoStartArmed = false
        location.resetTrack()
        location.start()
        addLog("行程自动开始")
        if #available(iOS 16.2, *) {
            TripLiveActivityManager.shared.startIfNeeded()
            updateLiveActivity(force: true)
        }
        persistSnapshotIfNeeded(now: Date(), force: true)
    }

    /// 手动“保存/结束”
    func endTrip() {
        guard live.tripActive || live.tripPhase != .idle else { return }
        finishTrip(reason: "手动保存")
    }

    func finishTrip(reason: String) {
        let wasActive = live.tripActive || live.tripPhase != .idle
        guard wasActive else { return }
        live.tripPhase = .idle
        live.tripActive = false
        live.engineOffElapsed = 0
        engineOffSince = nil
        autoStartArmed = false
        if live.tripKm >= 0.05 {
            let pts = location.points
            let t = Trip(start: live.tripStart, dur: max(1, live.tripSeconds), km: live.tripKm,
                         fuelL: live.tripFuelL, maxSpeed: live.tripMaxSpeed,
                         harshAccel: live.harshAccel, harshBrake: live.harshBrake,
                         score: tripScoreNow(), points: pts, end: Date())
            trips.add(t)
            notifySuccess()
            geocodeTrip(t)
            addLog(String(format: "行程已保存（%@）: %.1f km / %.1f L/100km / 评分 %d", reason, live.tripKm, t.avgL100, t.score))
        } else {
            addLog("行程过短，未保存（\(reason)）")
        }
        location.stop()
        trips.clearActive()
        lastSnapshotAt = Date.distantPast
        if #available(iOS 16.2, *) {
            TripLiveActivityManager.shared.end()
        }
        syncWidgetState(now: Date(), force: true, reload: true)
    }

    func tripScoreNow() -> Int {
        max(40, min(100, 100 - live.harshAccel * 8 - live.harshBrake * 12))
    }

    func newTrip() {
        if live.tripActive || live.tripPhase != .idle { finishTrip(reason: "新行程") }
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
        live.engineOffElapsed = 0
        harshState = 0
        engineOffSince = nil
        if live.tripPhase == .engineOffPending {
            live.tripPhase = .recording
            location.start()
        }
        location.resetTrack()
        addLog("行程已清零")
        if live.tripPhase == .recording {
            persistSnapshotIfNeeded(now: Date(), force: true)
        } else {
            trips.clearActive()
        }
    }

    // MARK: - 快照 / 恢复

    func persistSnapshotIfNeeded(now: Date, force: Bool = false) {
        guard live.tripPhase == .recording || live.tripPhase == .engineOffPending else { return }
        if !force && now.timeIntervalSince(lastSnapshotAt) < 10 { return }
        lastSnapshotAt = now
        let snap = TripSnapshot(start: live.tripStart, km: live.tripKm, seconds: live.tripSeconds,
                                fuelL: live.tripFuelL, maxSpeed: live.tripMaxSpeed,
                                harshAccel: live.harshAccel, harshBrake: live.harshBrake,
                                points: location.points, savedAt: now)
        trips.saveActive(snap)
    }

    /// App 启动时调用：恢复上次未结束的行程
    func restoreActiveTrip() {
        guard let s = trips.loadActive() else { return }
        let age = Date().timeIntervalSince(s.savedAt)
        if age > 6 * 3600 {
            // 太久以前（超过 6 小时）的快照：直接归档保存
            if s.km >= 0.05 {
                let t = Trip(start: s.start, dur: max(1, s.seconds), km: s.km, fuelL: s.fuelL,
                             maxSpeed: s.maxSpeed, harshAccel: s.harshAccel, harshBrake: s.harshBrake,
                             score: max(40, min(100, 100 - s.harshAccel * 8 - s.harshBrake * 12)),
                             points: s.points, end: s.savedAt)
                trips.add(t)
            }
            trips.clearActive()
            return
        }
        live.tripStart = s.start
        live.tripKm = s.km
        live.tripSeconds = s.seconds
        live.tripFuelL = s.fuelL
        live.tripMaxSpeed = s.maxSpeed
        live.harshAccel = s.harshAccel
        live.harshBrake = s.harshBrake
        live.avgL100 = s.km > 0.05 ? s.fuelL / s.km * 100 : -1
        live.tripPhase = .recording
        live.tripActive = true
        location.points = s.points
        autoStartArmed = false
        addLog(String(format: "恢复上次未结束的行程（%.1f km）", s.km))
        if #available(iOS 16.2, *) {
            TripLiveActivityManager.shared.restoreIfNeeded()
        }
    }

    /// RootView 申请完定位权限后调用
    func resumeAfterLaunch() {
        if live.tripPhase == .recording || live.tripPhase == .engineOffPending {
            location.start()
        }
    }

    /// 熄火 5 分钟后自动断开 BLE（在行程自动结束之后）
    func checkEngineOffDisconnect(_ now: Date) {
        guard settings.engineOffDisconnect else {
            engineOffDisconnectSince = nil
            return
        }
        if engineOffCondition {
            if engineOffDisconnectSince == nil { engineOffDisconnectSince = now }
            if let t = engineOffDisconnectSince, now.timeIntervalSince(t) >= 300 {
                engineOffDisconnectSince = nil
                if live.tripActive || live.tripPhase != .idle {
                    finishTrip(reason: "熄火自动结束")
                }
                addLog("熄火 5 分钟，自动断开")
                disconnectInternal(status: "已熄火，自动断开")
            }
        } else {
            engineOffDisconnectSince = nil
        }
    }
}
