import SwiftUI

/// PickUp on Apple Watch: Istanbul prayer times, computed on the watch itself. The watch face
/// complications live in the PickUpWatchWidgets extension.
@main
struct PickUpWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchPrayerView()
        }
    }
}

/// The next time and how long until it (yellow under 15 minutes, red under 10), then the day.
struct WatchPrayerView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            if let next = PrayerTimes.next(after: now) {
                List {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(next.name, systemImage: next.symbol)
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(StartTime.clock(next.date))
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        PrayerRemainingText(next: next.date, now: now, unitFont: .system(.footnote, design: .rounded))
                            .font(.system(.title3, design: .rounded).weight(.semibold))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sıradaki vakit \(next.name), \(StartTime.clock(next.date)), \(PrayerTimes.remaining(until: next.date, from: now)) kaldı")
                    .listRowBackground(Color.clear)

                    Section("İstanbul") {
                        ForEach(PrayerTimes.day(next.date)) { prayer in
                            HStack {
                                Label(prayer.name, systemImage: prayer.symbol)
                                Spacer()
                                Text(StartTime.clock(prayer.date))
                                    .monospacedDigit()
                            }
                            .fontWeight(prayer.id == next.id ? .semibold : .regular)
                            .foregroundStyle(prayer.id == next.id ? Color.primary : Color.secondary)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            } else {
                Text("Vakitler hesaplanamadı")
            }
        }
    }
}
