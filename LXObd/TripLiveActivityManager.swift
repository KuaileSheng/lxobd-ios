import Foundation
import ActivityKit

/// Live Activity（灵动岛 / 锁屏）管理
@available(iOS 16.2, *)
final class TripLiveActivityManager {
    static let shared = TripLiveActivityManager()
    private var current: Activity<TripActivityAttributes>?
    private var lastUpdate = Date.distantPast

    func startIfNeeded() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if let act = Activity<TripActivityAttributes>.activities.first {
            current = act
            return
        }
        guard current == nil else { return }
        let attrs = TripActivityAttributes(startTime: Date())
        let state = TripActivityAttributes.ContentState(km: 0, seconds: 0, avgL100: -1, voltage: 0,
                                                        phase: TripPhase.recording.rawValue, engineOffRemaining: 0)
        let content = ActivityContent(state: state, staleDate: nil)
        do {
            current = try Activity<TripActivityAttributes>.request(attributes: attrs, content: content, pushType: nil)
        } catch {
            current = nil
        }
    }

    func update(km: Double, seconds: Double, avgL100: Double, voltage: Double,
                phase: TripPhase, engineOffRemaining: Int, force: Bool = false) {
        guard let act = current ?? Activity<TripActivityAttributes>.activities.first else { return }
        current = act
        let now = Date()
        if !force && now.timeIntervalSince(lastUpdate) < 5 { return }
        lastUpdate = now
        let state = TripActivityAttributes.ContentState(km: km, seconds: seconds, avgL100: avgL100,
                                                        voltage: voltage, phase: phase.rawValue,
                                                        engineOffRemaining: engineOffRemaining)
        let content = ActivityContent(state: state, staleDate: nil)
        Task { await act.update(content) }
    }

    func end() {
        guard let act = current ?? Activity<TripActivityAttributes>.activities.first else {
            current = nil
            return
        }
        let state = TripActivityAttributes.ContentState(km: 0, seconds: 0, avgL100: -1, voltage: 0,
                                                        phase: "ended", engineOffRemaining: 0)
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(3600)))
        }
        current = nil
    }

    func restoreIfNeeded() {
        if let act = Activity<TripActivityAttributes>.activities.first {
            current = act
        }
    }
}
