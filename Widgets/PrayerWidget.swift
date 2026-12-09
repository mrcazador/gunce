import SwiftUI
import WidgetKit

struct PrayerEntry: TimelineEntry {
    let date: Date
}

/// Times are computed on the device. The timeline has an entry every minute until the next
/// prayer time (so "12 dk" counts down without seconds), then asks for a new one.
struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry {
        PrayerEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(PrayerEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date.now
        guard let next = PrayerTimes.next(after: now) else {
            completion(Timeline(entries: [PrayerEntry(date: now)], policy: .after(now.addingTimeInterval(3600))))
            return
        }
        // Prayer times fall on whole minutes, so counting back from the next one in steps of
        // a minute lands every entry on a minute change.
        var entries = [PrayerEntry(date: now)]
        var t = next.date
        var minuteMarks: [Date] = []
        while t > now, minuteMarks.count < 720 {
            minuteMarks.append(t)
            t = t.addingTimeInterval(-60)
        }
        entries += minuteMarks.reversed().map { PrayerEntry(date: $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Istanbul prayer times on the Lock Screen and Home Screen: when the next time comes in and
/// how long until it.
struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTimes", provider: PrayerProvider()) { entry in
            PrayerWidgetView(now: entry.date)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Ezan vakitleri")
        .description("İstanbul için sıradaki vakit ve kalan süre.")
        #if os(watchOS)
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .accessoryCorner])
        #else
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])
        #endif
    }
}

private struct PrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let now: Date

    var body: some View {
        if let next = PrayerTimes.next(after: now) {
            let minutes = PrayerTimes.minutesLeft(until: next.date, from: now)
            let left = PrayerTimes.remaining(until: next.date, from: now)
            Group {
                switch family {
                case .accessoryInline:
                    Label("\(next.name) \(StartTime.clock(next.date)) · \(left)", systemImage: next.symbol)
                case .accessoryCircular:
                    circular(next, minutes: minutes)
                case .accessoryRectangular:
                    rectangular(next, minutes: minutes)
                #if os(watchOS)
                case .accessoryCorner:
                    corner(next, minutes: minutes)
                #endif
                default:
                    small(next, minutes: minutes)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(next.name) \(StartTime.clock(next.date)), \(left) kaldı")
        } else {
            Text("Vakitler hesaplanamadı")
                .font(.caption)
        }
    }

    // MARK: Lock Screen

    /// Two lines: when it comes in, and how long until it, big.
    private func rectangular(_ next: PrayerTimes.Prayer, minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: next.symbol)
                Text("\(next.name) \(StartTime.clock(next.date))")
            }
            .font(.system(.headline, design: .rounded).weight(.semibold))
            remaining(next, minutes: minutes, unitFont: .system(.subheadline, design: .rounded).weight(.semibold))
                .font(.system(.title2, design: .rounded).weight(.bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The remaining time. In colour it turns yellow under 15 minutes and red under 10; on the
    /// Lock Screen, where widgets show no colour, it sits in a soft capsule under 15 minutes
    /// and a solid one, with the text cut out, under 10.
    @ViewBuilder
    private func remaining(_ next: PrayerTimes.Prayer, minutes: Int, unitFont: Font) -> some View {
        let urgency = PrayerTimes.Urgency(minutesLeft: minutes)
        let text = PrayerTimes.remainingText(until: next.date, from: now, unitFont: unitFont)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        if renderingMode == .fullColor {
            text.foregroundStyle(urgency.tint ?? Color.primary)
        } else {
            switch urgency {
            case .calm:
                text.widgetAccentable()
            case .soon:
                text
                    .padding(.horizontal, 6)
                    .background(AccessoryWidgetBackground().clipShape(Capsule()))
                    .widgetAccentable()
            case .imminent:
                text
                    .padding(.horizontal, 6)
                    .foregroundStyle(.black)
                    .blendMode(.destinationOut)
                    .background(Capsule().fill(.white))
                    .compositingGroup()
                    .widgetAccentable()
            }
        }
    }

    /// An open ring that fills from the last prayer time to the next; the time in the middle
    /// (the minutes left once under an hour), the name in the gap.
    private func circular(_ next: PrayerTimes.Prayer, minutes: Int) -> some View {
        let start = PrayerTimes.previous(before: now)?.date ?? next.date.addingTimeInterval(-3600)
        let span = max(60, next.date.timeIntervalSince(start))
        let progress = min(1, max(0, now.timeIntervalSince(start) / span))
        return Gauge(value: progress) {
            Text(next.name)
        } currentValueLabel: {
            // Sized to sit inside the ring with room around it: the number, "dk" small beneath.
            if minutes < 60 {
                VStack(spacing: -3) {
                    Text(verbatim: String(minutes))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("dk")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                }
            } else {
                Text(StartTime.clock(next.date))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
            }
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    #if os(watchOS)
    /// A watch face corner: the icon (the minutes left, once under an hour) in the corner, and
    /// the name and time along the curve.
    private func corner(_ next: PrayerTimes.Prayer, minutes: Int) -> some View {
        let urgency = PrayerTimes.Urgency(minutesLeft: minutes)
        return Group {
            if minutes < 60 {
                VStack(spacing: -3) {
                    Text(verbatim: String(minutes))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("dk")
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                }
                .foregroundStyle(urgency.tint ?? Color.primary)
            } else {
                Image(systemName: next.symbol)
                    .font(.system(size: 20, weight: .medium))
            }
        }
        .widgetAccentable()
        .widgetLabel {
            Text("\(next.name) \(StartTime.clock(next.date))")
        }
    }
    #endif

    // MARK: Home Screen

    private func small(_ next: PrayerTimes.Prayer, minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(next.name, systemImage: next.symbol)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(.secondary)
            Text(StartTime.clock(next.date))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
            remaining(next, minutes: minutes, unitFont: .system(.caption, design: .rounded).weight(.semibold))
                .font(.system(.title3, design: .rounded).weight(.semibold))
            Spacer(minLength: 6)
            // The whole day, small: three rows of two.
            let day = PrayerTimes.day(next.date)
            if day.count == 6 {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 2) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            dayCell(day[row * 2], isNext: day[row * 2].id == next.id)
                            dayCell(day[row * 2 + 1], isNext: day[row * 2 + 1].id == next.id)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func dayCell(_ prayer: PrayerTimes.Prayer, isNext: Bool) -> some View {
        HStack(spacing: 3) {
            Text(prayer.shortName)
            Text(StartTime.clock(prayer.date))
                .monospacedDigit()
                .fixedSize()
        }
        .font(.system(size: 11, weight: isNext ? .bold : .regular, design: .rounded))
        .foregroundStyle(isNext ? Color.primary : Color.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

#Preview("Kilit ekranı", as: .accessoryRectangular) {
    PrayerWidget()
} timeline: {
    PrayerEntry(date: .now)
}

#Preview("Yuvarlak", as: .accessoryCircular) {
    PrayerWidget()
} timeline: {
    PrayerEntry(date: .now)
}

#if !os(watchOS)
#Preview("Küçük", as: .systemSmall) {
    PrayerWidget()
} timeline: {
    PrayerEntry(date: .now)
}
#endif
