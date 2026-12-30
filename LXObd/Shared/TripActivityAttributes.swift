import Foundation
#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.1, *)
struct TripActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var km: Double
        var seconds: Double
        var avgL100: Double
        var voltage: Double
        var phase: String
        var engineOffRemaining: Int
    }

    var startTime: Date
}
#endif
