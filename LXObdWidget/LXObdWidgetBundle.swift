import WidgetKit
import SwiftUI

@main
struct LXObdWidgetBundle: WidgetBundle {
    var body: some Widget {
        TripWidget()
        TripLiveActivityWidget()
    }
}
