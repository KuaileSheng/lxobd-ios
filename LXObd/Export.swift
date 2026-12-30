import Foundation

enum TripExportKind {
    case gpx
    case csv
}

/// 行程导出：GPX（轨迹） / CSV（轨迹点 + 速度）
enum TripExport {
    static func gpxString(_ trip: Trip) -> String {
        let iso = ISO8601DateFormatter()
        var lines: [String] = []
        lines.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
        lines.append("<gpx version=\"1.1\" creator=\"LX OBD\" xmlns=\"http://www.topografix.com/GPX/1/1\">")
        lines.append("  <metadata><time>\(iso.string(from: trip.start))</time></metadata>")
        lines.append("  <trk>")
        lines.append("    <name>LX OBD \(Metrics.dayLabel(trip.start))</name>")
        lines.append("    <trkseg>")
        for p in trip.points {
            let t = Date(timeIntervalSince1970: p.t)
            lines.append(String(format: "      <trkpt lat=\"%.6f\" lon=\"%.6f\">", p.lat, p.lon))
            lines.append("        <time>\(iso.string(from: t))</time>")
            lines.append(String(format: "        <extensions><speed>%.1f</speed></extensions>", p.v))
            lines.append("      </trkpt>")
        }
        lines.append("    </trkseg>")
        lines.append("  </trk>")
        lines.append("</gpx>")
        return lines.joined(separator: "\n")
    }

    static func csvString(_ trip: Trip) -> String {
        let iso = ISO8601DateFormatter()
        var lines: [String] = ["time,lat,lon,speed_kmh"]
        for p in trip.points {
            let t = Date(timeIntervalSince1970: p.t)
            lines.append(String(format: "%@,%.6f,%.6f,%.1f", iso.string(from: t), p.lat, p.lon, p.v))
        }
        return lines.joined(separator: "\n")
    }

    static func fileURL(trip: Trip, kind: TripExportKind) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LXObdExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        let base = "LXObd-" + f.string(from: trip.start)
        let url: URL
        let content: String
        switch kind {
        case .gpx:
            url = dir.appendingPathComponent(base + ".gpx")
            content = gpxString(trip)
        case .csv:
            url = dir.appendingPathComponent(base + ".csv")
            content = csvString(trip)
        }
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
