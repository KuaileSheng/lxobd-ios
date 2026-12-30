import Foundation

/// ELM327 响应解析 + OBD-II Mode 01 PID 公式（与 Android 版 PidParser 一致）
enum PidParser {
    static let candidates: [String] = ["04","05","06","07","0B","0C","0D","0E","0F","10","11","1F","21","2F","31","33","42","44","46","5C","5E"]

    /// 把 ELM327 文本响应转成字节数组（去掉 > 提示符、多帧行号 "0:"、SEARCHING 等提示）
    static func hexBytes(_ resp: String) -> [UInt8] {
        var out = ""
        for rawLine in resp.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if line.isEmpty { continue }
            if line.contains("SEARCHING") || line.contains("NO DATA") || line.contains("BUS INIT") ||
               line.contains("STOPPED") || line.contains("UNABLE") || line.contains("CAN ERROR") ||
               line.contains("BUS ERROR") || line.contains("ERROR") { continue }
            if line.hasPrefix(">") { line.removeFirst() }
            if line.count >= 2 {
                let second = line[line.index(after: line.startIndex)]
                if second == ":" { line.removeFirst(2) }
            }
            for ch in line where ch.isHexDigit { out.append(ch) }
        }
        var bytes: [UInt8] = []
        var i = out.startIndex
        while i < out.endIndex {
            let j = out.index(i, offsetBy: 2, limitedBy: out.endIndex) ?? out.endIndex
            if j > i, let b = UInt8(out[i..<j], radix: 16) { bytes.append(b) }
            i = j
        }
        return bytes
    }

    static func bytesAfter(_ bytes: [UInt8], _ prefix: [UInt8]) -> [UInt8]? {
        guard bytes.count >= prefix.count else { return nil }
        for i in 0...(bytes.count - prefix.count) {
            if Array(bytes[i..<(i + prefix.count)]) == prefix {
                return Array(bytes[(i + prefix.count)...])
            }
        }
        return nil
    }

    /// 解析 01XX 响应，返回 41 XX 之后的数据字节
    static func data(_ resp: String, pid: String) -> [UInt8]? {
        guard let pidByte = UInt8(pid, radix: 16) else { return nil }
        let b = hexBytes(resp)
        return bytesAfter(b, [0x41, pidByte])
    }

    /// 解析 02XX 00 冻结帧响应，返回 42 XX 00 之后的数据字节
    static func dataMode2(_ resp: String, pid: String) -> [UInt8]? {
        guard let pidByte = UInt8(pid, radix: 16) else { return nil }
        let b = hexBytes(resp)
        return bytesAfter(b, [0x42, pidByte, 0x00])
    }

    /// 冻结帧触发故障码（02 02 00）
    static func parseMode2Dtc(_ resp: String) -> String? {
        guard let rest = dataMode2(resp, pid: "02"), rest.count >= 2 else { return nil }
        if rest[0] == 0 && rest[1] == 0 { return nil }
        return dtcCode(rest[0], rest[1])
    }

    /// 解析 01 01 就绪状态（MIL + DTC 数 + 连续/非连续监测就绪位）
    static func parseReadiness(_ resp: String) -> ReadinessStatus? {
        let b = hexBytes(resp)
        guard let rest = bytesAfter(b, [0x41, 0x01]), rest.count >= 4 else { return nil }
        let a = rest[0], bb = rest[1], cc = rest[2], dd = rest[3]
        var st = ReadinessStatus()
        st.milOn = (a & 0x80) != 0
        st.dtcCount = Int(a & 0x7F)
        var items: [ReadinessItem] = []
        // 连续监测：bit0-2 支持，bit4-6 未完成
        if (bb & 0x01) != 0 { items.append(ReadinessItem(id: "misfire", name: "失火监测", ready: (bb & 0x10) == 0)) }
        if (bb & 0x02) != 0 { items.append(ReadinessItem(id: "fuel", name: "燃油系统", ready: (bb & 0x20) == 0)) }
        if (bb & 0x04) != 0 { items.append(ReadinessItem(id: "comp", name: "综合部件", ready: (bb & 0x40) == 0)) }
        let names = ["催化器", "加热催化器", "蒸发系统", "二次空气", "空调制冷剂", "氧传感器", "氧传感器加热", "EGR/VVT"]
        for i in 0..<8 {
            let bit = UInt8(1 << i)
            if (cc & bit) != 0 {
                items.append(ReadinessItem(id: "nc\(i)", name: names[i], ready: (dd & bit) == 0))
            }
        }
        st.items = items
        return st
    }

    static func isSupported(_ bitmap: [UInt8], base: Int, pid: Int) -> Bool {
        let offset = pid - base
        guard offset >= 0, offset < 32, bitmap.count >= 4 else { return false }
        let byteIndex = offset / 8
        let bit = 7 - (offset % 8)
        return (bitmap[byteIndex] >> bit) & 1 == 1
    }

    static func apply(pid: String, data d: [UInt8], to live: inout LiveData) {
        func u16(_ i: Int) -> Double { Double(Int(d[i]) << 8 | Int(d[i + 1])) }
        switch pid {
        case "04": if d.count >= 1 { live.loadPct = Double(d[0]) * 100 / 255 }
        case "05": if d.count >= 1 { live.coolantC = Double(d[0]) - 40 }
        case "06": if d.count >= 1 { live.stftPct = (Double(d[0]) - 128) * 100 / 128 }
        case "07": if d.count >= 1 { live.ltftPct = (Double(d[0]) - 128) * 100 / 128 }
        case "0B": if d.count >= 1 { live.mapKpa = Double(d[0]) }
        case "0C": if d.count >= 2 { live.rpm = u16(0) / 4 }
        case "0D": if d.count >= 1 { live.speedKmh = Double(d[0]) }
        case "0E": if d.count >= 1 { live.timingDeg = Double(d[0]) / 2 - 64 }
        case "0F": if d.count >= 1 { live.intakeC = Double(d[0]) - 40 }
        case "10": if d.count >= 2 { live.mafGs = u16(0) / 100 }
        case "11": if d.count >= 1 { live.throttlePct = Double(d[0]) * 100 / 255 }
        case "1F": if d.count >= 2 { live.runtimeS = u16(0) }
        case "21": if d.count >= 2 { live.distSinceClearKm = u16(0) }
        case "2F": if d.count >= 1 { live.fuelPct = Double(d[0]) * 100 / 255 }
        case "31": if d.count >= 2 { live.distSinceClearKm = u16(0) }
        case "33": if d.count >= 1 { live.baroKpa = Double(d[0]) }
        case "42": if d.count >= 2 { live.voltageV = u16(0) / 1000 }
        case "44": if d.count >= 2 { live.lambda = u16(0) / 32768 }
        case "46": if d.count >= 1 { live.ambientC = Double(d[0]) - 40 }
        case "5C": if d.count >= 1 { live.oilC = Double(d[0]) - 40 }
        case "5E": if d.count >= 2 { live.fuelRateLh = u16(0) / 20 }
        default: break
        }
    }

    static func parseDtcList(_ resp: String, service: UInt8) -> [String] {
        let b = hexBytes(resp)
        guard let rest = bytesAfter(b, [service]) else { return [] }
        var codes: [String] = []
        var i = 0
        while i + 1 < rest.count {
            let a = rest[i], c = rest[i + 1]
            if a == 0 && c == 0 { break }
            codes.append(dtcCode(a, c))
            i += 2
        }
        return codes
    }

    static func dtcCode(_ a: UInt8, _ b: UInt8) -> String {
        let letters = ["P", "C", "B", "U"]
        let l = letters[Int((a >> 6) & 3)]
        return String(format: "%@%X%X%X%X", l, Int((a >> 4) & 0x3), Int(a & 0xF), Int((b >> 4) & 0xF), Int(b & 0xF))
    }

    static func parseVin(_ resp: String) -> String {
        let b = hexBytes(resp)
        guard var rest = bytesAfter(b, [0x49, 0x02]) else { return "" }
        if let f = rest.first, f == 0x01 { rest.removeFirst() }
        var s = ""
        for x in rest where x >= 0x20 && x <= 0x7E {
            s.append(Character(UnicodeScalar(x)))
        }
        let cleaned = s.filter { $0.isLetter || $0.isNumber }
        return String(cleaned.prefix(17))
    }

    static func protocolName(_ resp: String) -> String {
        let s = resp.uppercased().filter { !$0.isWhitespace }
        if s.hasPrefix("A6") || s == "6" { return "ISO 15765-4 CAN 11/500 (A6)" }
        if s.hasPrefix("A7") || s == "7" { return "ISO 15765-4 CAN 29/500 (A7)" }
        if s.hasPrefix("A8") || s == "8" { return "ISO 15765-4 CAN 11/250 (A8)" }
        if s.hasPrefix("A9") || s == "9" { return "ISO 15765-4 CAN 29/250 (A9)" }
        if s.isEmpty { return "未知协议" }
        return "协议 " + s
    }

    static func protocolShort(_ resp: String) -> String {
        let s = resp.uppercased().filter { !$0.isWhitespace }
        if s.hasPrefix("A") { return String(s.prefix(2)) }
        if let f = s.first { return "A" + String(f) }
        return ""
    }
}
