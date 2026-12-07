import SwiftUI

extension PrayerTimes {
    /// How close the next time is: calm, under 15 minutes (yellow), under 10 minutes (red).
    enum Urgency {
        case calm, soon, imminent

        init(minutesLeft: Int) {
            self = minutesLeft < 10 ? .imminent : minutesLeft < 15 ? .soon : .calm
        }

        /// Yellow under 15 minutes, red under 10; nil leaves the text its usual colour.
        /// Darker than system yellow so it stays readable on the cream ground.
        var tint: Color? {
            switch self {
            case .calm: nil
            case .soon: Color(red: 0.83, green: 0.58, blue: 0.0)
            case .imminent: Color(red: 0.85, green: 0.19, blue: 0.15)
            }
        }
    }

    /// Whole minutes until `date`, rounded up, so the last minute still reads "1 dk".
    static func minutesLeft(until date: Date, from now: Date) -> Int {
        max(0, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
    }
}

/// "1 sa 12 dk" or "12 dk" until the next time, yellow under 15 minutes and red under 10.
struct PrayerRemainingText: View {
    let next: Date
    let now: Date

    var body: some View {
        let minutes = PrayerTimes.minutesLeft(until: next, from: now)
        Text(PrayerTimes.remaining(until: next, from: now))
            .monospacedDigit()
            .foregroundStyle(PrayerTimes.Urgency(minutesLeft: minutes).tint ?? Color.secondary)
    }
}
