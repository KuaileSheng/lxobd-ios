import Foundation

/// 自定义 PID 读取（Mode 01 / 22）+ 公式解析
extension ObdStore {
    /// 读取并解析一个自定义 PID；返回解析值（失败为 nil）和原始响应文本
    func readCustomPidValue(_ cp: CustomPid, timeout: TimeInterval = 1.5) async -> (value: Double?, raw: String) {
        let pidHex = cp.pid.uppercased().filter { $0.isHexDigit }
        guard !pidHex.isEmpty else { return (nil, "PID 为空") }
        let cmd = (cp.mode == "22" ? "22" : "01") + pidHex
        guard let resp = try? await ble.command(cmd, timeout: timeout) else {
            return (nil, "无响应/超时")
        }
        let bytes = PidParser.hexBytes(resp)
        let pidBytes = PidParser.hexBytes(pidHex)
        let prefix: [UInt8] = (cp.mode == "22" ? [0x62] : [0x41]) + pidBytes
        guard let data = PidParser.bytesAfter(bytes, prefix) else {
            return (nil, resp.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let count = max(1, min(4, cp.byteCount))
        let start = max(0, cp.byteIndex)
        guard data.count >= start + count else {
            return (nil, resp.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        var raw: Int64 = 0
        for i in 0..<count {
            raw = (raw << 8) | Int64(data[start + i])
        }
        if cp.signed {
            let bits = 8 * count
            let signBit: Int64 = Int64(1) << (bits - 1)
            let mask: Int64 = (Int64(1) << bits) - 1
            if (raw & signBit) != 0 {
                raw = raw - (mask + 1)
            }
        }
        let value = Double(raw) * cp.scale + cp.offset
        return (value, resp.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// 轮询循环中调用
    func readCustomPid(_ cp: CustomPid) async {
        let res = await readCustomPidValue(cp, timeout: 1.2)
        if let v = res.value, v.isFinite {
            if customValues[cp.id] != v { customValues[cp.id] = v }
            if customErrors[cp.id] != nil { customErrors[cp.id] = nil }
            customFailCounts[cp.id] = 0
        } else {
            let n = (customFailCounts[cp.id] ?? 0) + 1
            customFailCounts[cp.id] = n
            customErrors[cp.id] = "读取失败（\(n)/3）"
            if n >= 3, let idx = settings.customPids.firstIndex(where: { $0.id == cp.id }), settings.customPids[idx].enabled {
                settings.customPids[idx].enabled = false
                addLog("自定义 PID 连续读取失败，已停用：\(cp.name)")
            }
        }
    }

    /// 设置页“测试读取”
    func testCustomPid(_ cp: CustomPid) async -> String {
        pollPause = true
        defer { pollPause = false }
        let res = await readCustomPidValue(cp, timeout: 2.0)
        if let v = res.value, v.isFinite {
            let unit = cp.unit.isEmpty ? "" : " " + cp.unit
            let rawShort = res.raw.replacingOccurrences(of: "\n", with: " ").prefix(70)
            return String(format: "解析值：%.2f%@\n原始响应：%@", v, unit, String(rawShort))
        } else {
            let rawShort = res.raw.replacingOccurrences(of: "\n", with: " ").prefix(90)
            return "读取失败：\(rawShort)"
        }
    }
}
