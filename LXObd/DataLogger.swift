import Foundation

struct DataLogFile: Identifiable {
    let url: URL
    let name: String
    let size: Int64
    let date: Date
    var id: String { url.path }
}

/// 数据记录（Data Logging）+ 电压历史 持久化
extension ObdStore {
    func appSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("LXObd", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func dataLogDirectory() -> URL {
        let dir = appSupportDirectory().appendingPathComponent("logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func dataLogFiles() -> [DataLogFile] {
        let dir = dataLogDirectory()
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return [] }
        return urls.filter { $0.pathExtension.lowercased() == "csv" }.map { u in
            let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return DataLogFile(url: u, name: u.lastPathComponent,
                               size: Int64(vals?.fileSize ?? 0),
                               date: vals?.contentModificationDate ?? Date())
        }.sorted { $0.date > $1.date }
    }

    func startDataLog() {
        guard !dataLogActive else { return }
        if live.accelArmed || live.brakeArmed {
            addLog("性能测试中，无法开始数据记录")
            return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let name = "log-" + f.string(from: Date()) + ".csv"
        let url = dataLogDirectory().appendingPathComponent(name)
        let header = "time_ms,rpm,speed_kmh,coolant_c,voltage_v,load_pct,throttle_pct,fuel_pct,map_kpa,maf_gs,stft_pct,ltft_pct,timing_deg,fuel_rate_lh,iat_c,oil_c,ambient_c,lambda,afr,dist_clear_km,runtime_s,instant_l100\n"
        do {
            try header.write(to: url, atomically: true, encoding: .utf8)
            dataLogHandle = try FileHandle(forWritingTo: url)
            dataLogHandle?.seekToEndOfFile()
        } catch {
            addLog("无法创建数据记录文件")
            return
        }
        dataLogURL = url
        dataLogFileName = name
        dataLogRows = 0
        dataLogStartAt = Date()
        dataLogLastAppend = Date.distantPast
        dataLogActive = true
        addLog("开始数据记录: " + name)
    }

    func stopDataLog() {
        guard dataLogActive else { return }
        dataLogActive = false
        try? dataLogHandle?.close()
        dataLogHandle = nil
        addLog("停止数据记录: \(dataLogFileName)（\(dataLogRows) 行）")
    }

    func deleteDataLog(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    func tickDataLog(now: Date) {
        guard dataLogActive else { return }
        if now.timeIntervalSince(dataLogStartAt) > 1800 || dataLogRows >= 50000 {
            stopDataLog()
            addLog("数据记录达到上限（30 分钟 / 5 万行），已自动停止")
            return
        }
        if now.timeIntervalSince(dataLogLastAppend) < 1.0 { return }
        dataLogLastAppend = now
        appendDataLogRow(now: now)
    }

    private func appendDataLogRow(now: Date) {
        let l = live
        let ms = Int(now.timeIntervalSince(dataLogStartAt) * 1000)
        func f(_ v: Double, _ dec: Int = 0) -> String {
            String(format: dec == 0 ? "%.0f" : "%.\(dec)f", v)
        }
        var cols: [String] = []
        cols.append(String(ms))
        cols.append(f(l.rpm))
        cols.append(f(l.speedKmh))
        cols.append(f(l.coolantC))
        cols.append(f(l.voltageV, 3))
        cols.append(f(l.loadPct, 1))
        cols.append(f(l.throttlePct, 1))
        cols.append(f(l.fuelPct, 1))
        cols.append(f(l.mapKpa, 1))
        cols.append(f(l.mafGs, 2))
        cols.append(f(l.stftPct, 2))
        cols.append(f(l.ltftPct, 2))
        cols.append(f(l.timingDeg, 1))
        cols.append(f(l.fuelRateLh, 2))
        cols.append(f(l.intakeC))
        cols.append(f(l.oilC))
        cols.append(f(l.ambientC))
        cols.append(f(l.lambda, 3))
        cols.append(f(l.afr, 2))
        cols.append(f(l.distSinceClearKm))
        cols.append(f(l.runtimeS))
        cols.append(f(l.instantL100, 1))
        let line = cols.joined(separator: ",") + "\n"
        if let data = line.data(using: .utf8) {
            dataLogHandle?.write(data)
            dataLogRows += 1
        }
    }

    // MARK: - 电压历史

    private var voltageFileURL: URL {
        appSupportDirectory().appendingPathComponent("voltage.json")
    }

    func loadVoltageHistory() {
        guard let d = try? Data(contentsOf: voltageFileURL),
              let arr = try? JSONDecoder().decode([VoltageSample].self, from: d) else { return }
        voltageHistory = arr
    }

    private func saveVoltageHistory() {
        if let d = try? JSONEncoder().encode(voltageHistory) {
            try? d.write(to: voltageFileURL, options: .atomic)
        }
    }

    func recordVoltageIfNeeded(now: Date) {
        guard live.connected, live.voltageV > 0 else { return }
        if now.timeIntervalSince(voltageLastSaved) < 10 && !voltageHistory.isEmpty { return }
        voltageLastSaved = now
        let sample = VoltageSample(date: now, voltage: live.voltageV, engineOn: live.rpm > 0)
        var arr = voltageHistory
        arr.append(sample)
        if arr.count > 2000 { arr.removeFirst(arr.count - 2000) }
        voltageHistory = arr
        saveVoltageHistory()
    }

    func clearVoltageHistory() {
        voltageHistory = []
        saveVoltageHistory()
    }

    func voltageHealthText() -> String {
        guard let latest = voltageHistory.last else { return "暂无电压采样数据" }
        let v = latest.voltage
        if latest.engineOn {
            if v > 14.9 { return String(format: "充电电压偏高（%.1fV），请检查发电机/调节器", v) }
            if v < 13.0 { return String(format: "充电电压偏低（%.1fV），发电机或皮带可能异常", v) }
            return String(format: "充电电压正常（%.1fV）", v)
        } else {
            if v < 11.8 { return String(format: "静态电压偏低（%.1fV），电瓶可能老化，存在启动困难风险", v) }
            if v < 12.2 { return String(format: "静态电压略低（%.1fV），建议关注电瓶健康", v) }
            return String(format: "静态电压正常（%.1fV）", v)
        }
    }

    func currentVoltageText() -> String {
        live.voltageV > 0 ? String(format: "%.1f V", live.voltageV) : "—"
    }
}
