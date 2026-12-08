import SwiftUI
import Observation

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

/// The current minute, for views that `TimelineView` cannot drive, such as a menu bar label.
@Observable
final class MinuteClock {
    private(set) var now = Date.now
    @ObservationIgnored private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self else { return }
            let current = Date.now
            if Calendar.current.component(.minute, from: current) != Calendar.current.component(.minute, from: self.now) {
                self.now = current
            }
        }
    }
}

/// The menu bar item: the next prayer time ("İkindi 15:22"), and in its last 45 minutes how
/// long until it ("15:22 · 12 dk").
struct PrayerMenuBarLabel: View {
    let clock: MinuteClock

    var body: some View {
        if let next = PrayerTimes.next(after: clock.now) {
            let minutes = PrayerTimes.minutesLeft(until: next.date, from: clock.now)
            let time = StartTime.clock(next.date)
            Label(minutes <= 45 ? "\(time) · \(minutes) dk" : time, systemImage: next.symbol)
                .labelStyle(.titleAndIcon)
                .monospacedDigit()
                .accessibilityLabel("Sıradaki vakit \(next.name), \(time), \(PrayerTimes.remaining(until: next.date, from: clock.now)) kaldı")
        } else {
            Image(systemName: "moon.stars")
                .accessibilityLabel("Ezan vakitleri")
        }
    }
}

/// Opened from the prayer menu bar item: the next time and how long until it, then the day.
struct MacPrayerMenu: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 10) {
                if let next = PrayerTimes.next(after: now) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(next.name, systemImage: next.symbol)
                            .font(.headline)
                        Spacer(minLength: 8)
                        PrayerRemainingText(next: next.date, now: now, unitFont: .callout)
                            .font(.title3.weight(.semibold))
                    }
                    Divider()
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
                    Text("İstanbul · Diyanet")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(14)
            .frame(width: 240)
        }
    }
}
