import EventKit
import SwiftUI

/// "Bugün": the day around the list. Prayer times, today's calendar and daily chores, the
/// oldest stalled site, "Toparla" for paused work, the week one tap away, and every place
/// you left off. The plain to-do list itself is the first tab ("Liste").
struct NowView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                TodaySection()

                if !store.parkedTasks.isEmpty {
                    Section("Kaldığın yerler") {
                        ForEach(store.parkedTasks) { task in
                            ParkedRow(task: task)
                        }
                    }
                }
            }
            .themedBackground()
            .navigationTitle("Bugün")
            .navigationDestination(for: String.self) { id in
                TaskDetailView(taskID: id)
            }
            .refreshable { await store.refresh() }
        }
    }
}

/// Today at a glance under the active task: what is due or reminding today and the day's
/// calendar events, the oldest stalled site, and the full day and week one tap away.
private struct TodaySection: View {
    @Environment(AppStore.self) private var store
    @State private var events: [EKEvent] = []

    private struct Item: Identifiable {
        let id: String
        let time: Date
        let allDay: Bool
        let title: String
        let source: String
        let taskID: String?
    }

    var body: some View {
        let items = todayItems
        let stalled = store.city().stalled
        let chores = store.tasks.values
            .filter { $0.parentId == nil && $0.repeats != nil && $0.status != .archived && $0.deletedAt == nil }
            .filter { $0.isDueThisRound() || $0.isDoneThisRound() }
            .sorted { ($0.isDoneThisRound() ? 1 : 0, $0.title) < ($1.isDoneThisRound() ? 1 : 0, $1.title) }
        Section {
            PrayerTimesRow()
            // Daily work first: one tap closes today's round and plants something in the city.
            ForEach(chores) { task in
                ChoreRow(task: task)
            }
            if items.isEmpty && chores.isEmpty {
                Text("Bugün için planlanmış bir şey yok.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(items.filter { item in !chores.contains { $0.id == item.taskID } }.prefix(5)) { item in
                if let id = item.taskID {
                    NavigationLink(value: id) { row(item) }
                } else {
                    row(item)
                }
            }
            if let oldest = stalled.first {
                NavigationLink(value: oldest.id) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(stalled.count) inşaat duruyor")
                            Text("En eskisi: \(oldest.title), \(oldest.idleDays) gün")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "pause.circle")
                    }
                    .font(.subheadline)
                }
            }
            if store.parkedTasks.count >= 2 {
                Button {
                    store.reviewRequested = true
                } label: {
                    Label("Toparla · \(store.parkedTasks.count)/\(AppStore.pausedLimit) yarım iş", systemImage: "tray.full")
                }
                .accessibilityHint("Yarım işlerini tek tek gözden geçirirsin: devam, yarına ya da bırak")
            }
            NavigationLink {
                TodayView(startsInWeek: true)
            } label: {
                Label("Haftayı gör", systemImage: "calendar")
            }
        } header: {
            Text("Bugün")
        }
        .task { load() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in load() }
        .onChange(of: store.calendarSyncEnabled) { load() }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 12) {
            Text(item.time == .distantPast ? "Geçti" : item.allDay ? "Tüm gün" : StartTime.clock(item.time))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 52, alignment: .leading)
            Text(item.title)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 0)
            Text(item.source)
                .font(.caption)
                .foregroundStyle(item.time == .distantPast ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tertiary))
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func load() {
        guard !store.isDemo, store.calendarSyncEnabled else {
            events = []
            return
        }
        events = CalendarSync.shared.events(on: Calendar.current.startOfDay(for: .now))
    }

    /// Open tasks due or reminding today, then calendar events, in time order.
    private var todayItems: [Item] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        var items: [Item] = []
        for task in store.tasks.values where task.status.isOpen && task.deletedAt == nil {
            // Overdue work comes first, so it is not left behind in the week view.
            if let due = task.dueAt, due < start {
                items.append(Item(id: task.id, time: .distantPast, allDay: true, title: task.title, source: "Gecikmiş", taskID: task.id))
                continue
            }
            let times = [task.dueAt, task.remindAt].compactMap { $0 }.filter { calendar.isDateInToday($0) }
            if let first = times.min() {
                items.append(Item(id: task.id, time: first, allDay: false, title: task.title, source: "Görev", taskID: task.id))
            }
        }
        for event in events where event.startDate < end && event.endDate > start {
            let allDay = event.isAllDay || event.startDate < start
            items.append(Item(
                id: "event-\(event.eventIdentifier ?? UUID().uuidString)",
                time: allDay ? start : (event.startDate ?? start),
                allDay: allDay,
                title: event.title ?? "Etkinlik",
                source: "Takvim",
                taskID: nil
            ))
        }
        return items.sorted { $0.time < $1.time }
    }
}

/// Istanbul prayer times in Bugün: the next one and how long until it; open for the whole day.
private struct PrayerTimesRow: View {
    @State private var expanded = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            if let next = PrayerTimes.next(after: now) {
                DisclosureGroup(isExpanded: $expanded) {
                    ForEach(PrayerTimes.day(next.date)) { prayer in
                        HStack {
                            Label(prayer.name, systemImage: prayer.symbol)
                            Spacer()
                            Text(StartTime.clock(prayer.date))
                                .monospacedDigit()
                        }
                        .font(.subheadline.weight(prayer.id == next.id ? .semibold : .regular))
                        .foregroundStyle(prayer.id == next.id ? Color.primary : Color.secondary)
                        .accessibilityElement(children: .combine)
                    }
                } label: {
                    Label {
                        HStack {
                            Text("\(next.name) \(StartTime.clock(next.date))")
                            Spacer(minLength: 4)
                            PrayerRemainingText(next: next.date, now: now, unitFont: .caption2)
                                .font(.subheadline.weight(.medium))
                        }
                    } icon: {
                        Image(systemName: next.symbol)
                    }
                    .accessibilityLabel("Sıradaki vakit \(next.name), \(StartTime.clock(next.date)), \(PrayerTimes.remaining(until: next.date, from: now)) kaldı")
                }
            }
        }
    }
}

/// A repeating task in Bugün: a circle to tick off today's round, the title, how often.
private struct ChoreRow: View {
    @Environment(AppStore.self) private var store
    let task: TaskItem

    var body: some View {
        let done = task.isDoneThisRound()
        HStack(spacing: 12) {
            Button {
                if !done { Task { await store.complete(task) } }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? Color.themeSage : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(done)
            .accessibilityLabel(done ? "\(task.title), bugün yapıldı" : "\(task.title), yapıldı olarak işaretle")
            NavigationLink(value: task.id) {
                HStack {
                    Text(task.title)
                        .strikethrough(done)
                        .foregroundStyle(done ? .secondary : .primary)
                    Spacer(minLength: 0)
                    Label(task.repeats?.title ?? "", systemImage: "repeat")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(minHeight: 44)
    }
}

private struct ParkedRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let task: TaskItem

    private var resumeButton: some View {
        Button("Devam et") {
            store.requestStart(task)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .frame(minHeight: 44)
        .accessibilityHint("Bu görevi aktif yapar")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if typeSize.isAccessibilitySize {
                Text(task.title)
                    .font(.headline)
                resumeButton
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(task.title)
                        .font(.headline)
                    Spacer(minLength: 0)
                    resumeButton
                }
            }
            if let note = task.parkNote, !note.isEmpty {
                ParkNoteText(note: note)
            }
            // Full details when they fit on one line, the essentials when they don't.
            ViewThatFits(in: .horizontal) {
                meta(showReason: true)
                meta(showReason: false)
                VStack(alignment: .leading, spacing: 2) { metaItems(showReason: true) }
                    .labelStyle(.titleAndIcon)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        // The whole row opens the task; a hidden link keeps the visible button tappable
        // and avoids a disclosure chevron in the middle of the row.
        .background {
            NavigationLink(value: task.id) { EmptyView() }
                .opacity(0)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Devam et", systemImage: "play") {
                store.requestStart(task)
            }
            .tint(Color.primary)
        }
        .contextMenu {
            Button("Devam et", systemImage: "play") { store.requestStart(task) }
            Button("Bitti", systemImage: "checkmark") {
                Task { await store.complete(task) }
            }
        }
    }

    private func meta(showReason: Bool) -> some View {
        HStack(spacing: 10) { metaItems(showReason: showReason) }
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func metaItems(showReason: Bool) -> some View {
            if let area = store.area(task.areaId) {
                AreaLabel(area: area)
            }
            if showReason, let reason = task.parkReason {
                Label(reason.title, systemImage: reason.symbol)
            }
            let idle = Calendar.current.dateComponents([.day], from: store.lastProgress(of: task), to: .now).day ?? 0
            if idle >= AppStore.stalledAfterDays {
                Label("\(idle) gündür adım yok", systemImage: "pause.circle")
                    .foregroundStyle(Color.orange)
            } else if let parked = task.parkedAt {
                Text(parked, format: .relative(presentation: .named))
            }
    }
}
