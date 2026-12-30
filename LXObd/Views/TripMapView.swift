import SwiftUI
import MapKit

/// MapKit 地图：可拖动 / 双指缩放；轨迹用自定义 MKOverlayRenderer 按速度逐段着色；起点 / 当前位置标注
struct TripMapView: UIViewRepresentable {
    let points: [TripPoint]
    let frac: Double
    let fitToken: Int
    let dark: Bool
    let parked: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let mv = MKMapView(frame: .zero)
        mv.delegate = context.coordinator
        mv.isRotateEnabled = false
        mv.isPitchEnabled = false
        mv.showsCompass = false
        mv.isZoomEnabled = true
        mv.isScrollEnabled = true
        mv.overrideUserInterfaceStyle = dark ? .dark : .light
        mv.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 31.2341, longitude: 121.4699),
                                        latitudinalMeters: 2500, longitudinalMeters: 2500), animated: false)
        return mv
    }

    func updateUIView(_ mv: MKMapView, context: Context) {
        mv.overrideUserInterfaceStyle = dark ? .dark : .light
        context.coordinator.update(mapView: mv, points: points, frac: frac, fitToken: fitToken, parked: parked)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        private var overlay: TrackOverlay?
        private var startAnn: DotAnnotation?
        private var curAnn: DotAnnotation?
        private var lastFit = -1
        private var didFit = false
        private var lastCount = -1
        private var lastFrac = -1.0

        func update(mapView: MKMapView, points: [TripPoint], frac: Double, fitToken: Int, parked: Bool) {
            // 轨迹叠加层
            let o: TrackOverlay
            if let existing = overlay {
                o = existing
            } else {
                o = TrackOverlay()
                overlay = o
                mapView.addOverlay(o, level: .aboveLabels)
            }
            if o.points.count != points.count || lastFrac != frac {
                o.points = points
                o.frac = frac
                if let r = mapView.renderer(for: o) as? TrackOverlayRenderer {
                    r.setNeedsDisplay()
                }
            }
            lastFrac = frac
            lastCount = points.count

            // 起点 / 当前位置标注
            let shownCount = points.isEmpty ? 0 : max(2, Int(Double(points.count) * min(1, max(0, frac))))
            let shown = Array(points.prefix(min(points.count, shownCount)))
            let startPt = points.first
            let curPt = shown.last

            if startAnn == nil {
                let a = DotAnnotation()
                a.isStart = true
                a.title = "起点"
                startAnn = a
                mapView.addAnnotation(a)
            }
            if curAnn == nil {
                let a = DotAnnotation()
                a.title = "当前位置"
                curAnn = a
                mapView.addAnnotation(a)
            }
            if let s = startAnn {
                if let p = startPt {
                    s.coordinate = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)
                    s.hidden = false
                } else {
                    s.hidden = true
                }
                mapView.view(for: s)?.isHidden = s.hidden
            }
            if let c = curAnn {
                if let p = curPt {
                    c.coordinate = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)
                    c.hidden = false
                } else {
                    c.hidden = true
                }
                if let v = mapView.view(for: c) {
                    v.isHidden = c.hidden
                }
                if let v = mapView.view(for: c) as? DotAnnotationView {
                    v.parked = parked
                }
            }

            // 首次拿到轨迹点 / 切换行程时缩放到轨迹范围
            if fitToken != lastFit {
                lastFit = fitToken
                didFit = false
            }
            if !didFit && !points.isEmpty {
                didFit = true
                fit(mapView: mapView, points: points)
            }
        }

        private func fit(mapView: MKMapView, points: [TripPoint]) {
            var rect = MKMapRect.null
            for p in points {
                let mp = MKMapPoint(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon))
                rect = rect.union(MKMapRect(x: mp.x, y: mp.y, width: 0, height: 0))
            }
            if rect.size.width < 200 && rect.size.height < 200 {
                let c = CLLocationCoordinate2D(latitude: points[0].lat, longitude: points[0].lon)
                mapView.setRegion(MKCoordinateRegion(center: c, latitudinalMeters: 700, longitudinalMeters: 700), animated: true)
            } else {
                mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 46, left: 40, bottom: 60, right: 40), animated: true)
            }
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let o = overlay as? TrackOverlay {
                return TrackOverlayRenderer(overlay: o)
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let dot = annotation as? DotAnnotation else { return nil }
            let id = "dot"
            let v = (mapView.dequeueReusableAnnotationView(withIdentifier: id) as? DotAnnotationView)
                ?? DotAnnotationView(annotation: dot, reuseIdentifier: id)
            v.annotation = dot
            v.isStart = dot.isStart
            v.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
            v.backgroundColor = .clear
            v.isOpaque = false
            v.canShowCallout = false
            v.isEnabled = false
            v.displayPriority = .required
            v.isHidden = dot.hidden
            return v
        }
    }
}

/// 轨迹叠加层（覆盖全世界，绘制时只画可见区域内的线段）
final class TrackOverlay: NSObject, MKOverlay {
    var points: [TripPoint] = []
    var frac: Double = 1
    var boundingMapRect: MKMapRect { MKMapRect.world }
    var coordinate: CLLocationCoordinate2D {
        if let p = points.first { return CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon) }
        return CLLocationCoordinate2D(latitude: 31.2341, longitude: 121.4699)
    }
}

/// 按速度逐段着色绘制轨迹（蓝 0 → 绿 30 → 黄 60 → 橙 90 → 红 120+ km/h）
final class TrackOverlayRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let o = overlay as? TrackOverlay, o.points.count >= 2 else { return }
        let pts = o.points
        let n = max(2, Int(Double(pts.count) * min(1, max(0, o.frac))))
        let shown = Array(pts.prefix(min(pts.count, n)))
        guard shown.count >= 2 else { return }

        let mapPts: [CGPoint] = shown.map { p in
            point(for: MKMapPoint(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)))
        }
        let margin = 12.0 / zoomScale
        let clipRect = CGRect(x: mapRect.origin.x, y: mapRect.origin.y, width: mapRect.size.width, height: mapRect.size.height)
            .insetBy(dx: -margin, dy: -margin)

        context.saveGState()
        context.setLineCap(.round)
        context.setLineJoin(.round)

        // 底衬
        context.setLineWidth(9.0 / zoomScale)
        context.setStrokeColor(UIColor.black.withAlphaComponent(0.55).cgColor)
        context.beginPath()
        var started = false
        for i in 0..<shown.count {
            let a = mapPts[i]
            let b = mapPts[min(i + 1, shown.count - 1)]
            if !clipRect.contains(a) && !clipRect.contains(b) { started = false; continue }
            if !started { context.move(to: a); started = true }
            context.addLine(to: b)
        }
        context.strokePath()

        // 按速度逐段着色
        context.setLineWidth(5.0 / zoomScale)
        for i in 1..<shown.count {
            let a = mapPts[i - 1]
            let b = mapPts[i]
            if !clipRect.contains(a) && !clipRect.contains(b) { continue }
            context.setStrokeColor(TrackColors.speed(shown[i].v).cgColor)
            context.beginPath()
            context.move(to: a)
            context.addLine(to: b)
            context.strokePath()
        }
        context.restoreGState()
    }
}

final class DotAnnotation: MKPointAnnotation {
    var isStart = false
    var hidden = false
}

final class DotAnnotationView: MKAnnotationView {
    var isStart = false { didSet { setNeedsDisplay() } }
    var parked = false { didSet { setNeedsDisplay() } }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let d: CGFloat = isStart ? 16 : 20
        let r = CGRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        if isStart {
            ctx.setFillColor(UIColor.systemBackground.cgColor)
            ctx.fillEllipse(in: r)
            ctx.setStrokeColor(UIColor.systemGreen.cgColor)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in: r)
        } else {
            ctx.setFillColor((parked ? UIColor.systemOrange : UIColor.systemGreen).cgColor)
            ctx.fillEllipse(in: r)
            ctx.setStrokeColor(UIColor.systemBackground.cgColor)
            ctx.setLineWidth(2.5)
            ctx.strokeEllipse(in: r)
        }
    }
}
