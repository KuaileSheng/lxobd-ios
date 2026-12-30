import Foundation
import CoreLocation

/// iPhone 自带 GPS：记录当前行程的轨迹点（带速度）
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var points: [TripPoint] = []
    @Published var authStatus: CLAuthorizationStatus = .notDetermined
    @Published var running = false
    @Published var lastError: String?
    @Published var current: CLLocationCoordinate2D?

    private let manager = CLLocationManager()
    private let maxPoints = 20000

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        authStatus = manager.authorizationStatus
    }

    func requestPermission() {
        if authStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// 申请“始终”定位（后台/锁屏也能持续记录轨迹）
    func requestAlways() {
        if authStatus == .authorizedWhenInUse {
            manager.requestAlwaysAuthorization()
        } else if authStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    func start() {
        guard CLLocationManager.locationServicesEnabled() else {
            lastError = "系统定位服务未开启"
            return
        }
        if authStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.allowsBackgroundLocationUpdates = (authStatus == .authorizedAlways)
        manager.startUpdatingLocation()
        running = true
    }

    func stop() {
        manager.stopUpdatingLocation()
        running = false
    }

    func resetTrack() {
        points.removeAll()
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        DispatchQueue.main.async {
            self.authStatus = st
            if st == .authorizedAlways {
                manager.allowsBackgroundLocationUpdates = true
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        var changed = false
        for loc in locations {
            guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 60 else { continue }
            current = loc.coordinate
            let v = max(0, loc.speed) * 3.6
            let p = TripPoint(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, v: v, t: loc.timestamp.timeIntervalSince1970)
            points.append(p)
            changed = true
        }
        if changed && points.count > maxPoints {
            points.removeFirst(points.count - maxPoints)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        lastError = error.localizedDescription
    }
}
