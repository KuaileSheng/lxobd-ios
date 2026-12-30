import Foundation
import CoreLocation

/// 行程起终点反向地理编码（自动命名）
extension ObdStore {
    func geocodeTrip(_ trip: Trip) {
        guard let first = trip.points.first, let last = trip.points.last else { return }
        Task { [weak self] in
            guard let self = self else { return }
            async let sName = Self.reverseName(lat: first.lat, lon: first.lon)
            async let eName = Self.reverseName(lat: last.lat, lon: last.lon)
            let s = await sName
            let e = await eName
            if s == nil && e == nil { return }
            guard var updated = self.trips.trip(id: trip.id) else { return }
            updated.startPlace = s
            updated.endPlace = e
            if updated.name == nil || updated.name?.isEmpty == true {
                if let s = s, let e = e {
                    updated.name = s == e ? s : "\(s) → \(e)"
                } else if let s = s {
                    updated.name = "\(s) 出发"
                } else if let e = e {
                    updated.name = "到 \(e)"
                }
            }
            self.trips.updateTrip(updated)
        }
    }

    private static func reverseName(lat: Double, lon: Double) async -> String? {
        let geocoder = CLGeocoder()
        let loc = CLLocation(latitude: lat, longitude: lon)
        guard let placemarks = try? await geocoder.reverseGeocodeLocation(loc),
              let p = placemarks.first else { return nil }
        if let n = p.name, !n.isEmpty { return n }
        if let t = p.thoroughfare, !t.isEmpty { return t }
        if let l = p.locality, !l.isEmpty { return l }
        return p.administrativeArea
    }
}
