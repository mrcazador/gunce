import SwiftUI
import WidgetKit

struct PrayerEntry: TimelineEntry {
    let date: Date
}

/// Computed on the device, so the timeline simply has one entry at each prayer time for the
/// next two days and asks for more when they run out.
struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry {
        PrayerEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(PrayerEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date.now
        let entries = [PrayerEntry(date: now)] + PrayerTimes.upcoming(after: now).map { PrayerEntry(date: $0.date) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Istanbul prayer times on the Lock Screen and Home Screen: the next time and how long until it.
struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTimes", provider: PrayerProvider()) { entry in
            PrayerWidgetView(now: entry.date)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Ezan vakitleri")
        .description("İstanbul için sıradaki vakit ve kalan süre.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])
    }
}

private struct PrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let now: Date

    var body: some View {
        let upcoming = PrayerTimes.upcoming(after: now)
        if let next = upcoming.first {
            switch family {
            case .accessoryInline:
                Label("\(next.name) \(StartTime.clock(next.date))", systemImage: next.symbol)
            case .accessoryCircular:
                circular(next)
            case .accessoryRectangular:
                rectangular(next, then: upcoming.dropFirst().first)
            default:
                small(next)
            }
        } else {
            Text("Vakitler hesaplanamadı")
                .font(.caption)
        }
    }

    private func circular(_ next: PrayerTimes.Prayer) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: next.symbol)
                    .font(.caption)
                Text(StartTime.clock(next.date))
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                Text(next.name)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .minimumScaleFactor(0.7)
            }
            .padding(2)
        }
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sıradaki vakit \(next.name), \(StartTime.clock(next.date))")
    }

    private func rectangular(_ next: PrayerTimes.Prayer, then: PrayerTimes.Prayer?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: next.symbol)
                Text("\(next.name) \(StartTime.clock(next.date))")
                    .fontWeight(.semibold)
            }
            .font(.system(.headline, design: .rounded))
            .widgetAccentable()
            Text(timerInterval: now...next.date, countsDown: true)
                .font(.system(.title3, design: .rounded).weight(.medium))
                .monospacedDigit()
            if let then {
                Text("Sonra \(then.name) \(StartTime.clock(then.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func small(_ next: PrayerTimes.Prayer) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("İstanbul")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(PrayerTimes.day(next.date)) { prayer in
                let isNext = prayer.id == next.id
                HStack(spacing: 6) {
                    Image(systemName: prayer.symbol)
                        .frame(width: 16)
                    Text(prayer.name)
                    Spacer(minLength: 4)
                    Text(StartTime.clock(prayer.date))
                        .monospacedDigit()
                }
                .font(.system(.caption, design: .rounded).weight(isNext ? .bold : .regular))
                .foregroundStyle(isNext ? Color.primary : Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#Preview("Kilit ekranı", as: .accessoryRectangular) {
    PrayerWidget()
} timeline: {
    PrayerEntry(date: .now)
}

#Preview("Küçük", as: .systemSmall) {
    PrayerWidget()
} timeline: {
    PrayerEntry(date: .now)
}
