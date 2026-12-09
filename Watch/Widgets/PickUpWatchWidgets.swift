import SwiftUI
import WidgetKit

/// Watch face complications: the same "Ezan vakitleri" widget as on the iPhone Lock Screen.
@main
struct PickUpWatchWidgets: WidgetBundle {
    var body: some Widget {
        PrayerWidget()
    }
}
