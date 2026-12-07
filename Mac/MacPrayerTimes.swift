import SwiftUI

/// Istanbul prayer times on the Mac: the next time, how long until it (yellow under 15
/// minutes, red under 10), and the whole day behind a disclosure.
struct MacPrayerTimes: View {
    /// The menu bar panel shows one line; the window can open the whole day.
    var compact = false
    @State private var expanded = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            if let next = PrayerTimes.next(after: now) {
                if compact {
                    summary(next, now: now)
                } else {
                    DisclosureGroup(isExpanded: $expanded) {
                        ForEach(PrayerTimes.day(next.date)) { prayer in
                            HStack {
                                Label(prayer.name, systemImage: prayer.symbol)
                                Spacer()
                                Text(StartTime.clock(prayer.date))
                                    .monospacedDigit()
                            }
                            .fontWeight(prayer.id == next.id ? .semibold : .regular)
                            .foregroundStyle(prayer.id == next.id ? Color.primary : Color.secondary)
                        }
                    } label: {
                        summary(next, now: now)
                    }
                }
            }
        }
    }

    private func summary(_ next: PrayerTimes.Prayer, now: Date) -> some View {
        HStack(spacing: 8) {
            Label(next.name, systemImage: next.symbol)
            Text(StartTime.clock(next.date))
                .fontWeight(.semibold)
                .monospacedDigit()
            Spacer(minLength: 4)
            PrayerRemainingText(next: next.date, now: now)
                .fontWeight(.medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sıradaki vakit \(next.name), \(StartTime.clock(next.date)), \(PrayerTimes.remaining(until: next.date, from: now)) kaldı")
    }
}
