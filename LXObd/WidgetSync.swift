import Foundation
import WidgetKit

/// 写入 App Group 共享快照，供 WidgetKit（主屏/锁屏/StandBy/CarPlay）读取
extension ObdStore {
    func syncWidgetState(now: Date, force: Bool = false, reload: Bool = false) {
        if !force && now.timeIntervalSince(lastWidgetSync) < 10 { return }
        lastWidgetSync = now
        var st = WidgetState()
        st.updatedAt = now
        st.connected = live.connected
        st.tripPhase = live.tripPhase.rawValue
        st.tripKm = live.tripKm
        st.tripSeconds = live.tripSeconds
        st.avgL100 = live.avgL100
        st.voltage = live.voltageV
        if let t = trips.trips.first {
            st.lastTrip = WidgetTripSummary(name: t.name, start: t.start, km: t.km, dur: t.dur,
                                            avgL100: t.avgL100, score: t.score)
        }
        let cal = Calendar.current
        let monthTrips = trips.trips.filter { cal.isDate($0.start, equalTo: Date(), toGranularity: .month) }
        st.monthKm = monthTrips.reduce(0) { $0 + $1.km }
        let monthFuel = monthTrips.reduce(0) { $0 + $1.fuelL }
        st.monthCost = monthFuel * settings.fuelPrice
        st.monthAvgL100 = st.monthKm > 0.5 ? monthFuel / st.monthKm * 100 : 0
        st.fuelPrice = settings.fuelPrice
        WidgetSharedStore.save(st)
        if reload {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
