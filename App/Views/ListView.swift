import SwiftUI

/// "Liste": the first screen. One plain to-do list: type a line to add it, tap the circle to
/// finish it, tap the row to open it. The task in hand sits pinned on top with the note of
/// where you left off, so the core idea stays in view without a second list to read.
struct ListView: View {
    @Environment(AppStore.self) private var store
    @State private var showSettings = false
    @State private var showDone = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                // Offline: changes are kept on the phone and sent when the connection is back.
                if store.isOffline || !store.outbox.isEmpty {
                    Label {
                        Text(store.outbox.isEmpty
                             ? "Çevrimdışı · bağlantı gelince eşitlenecek"
                             : "Çevrimdışı · \(store.outbox.count) değişiklik bağlantı gelince gönderilecek")
                    } icon: {
                        Image(systemName: "icloud.slash")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                }

                Section {
                    QuickAddRow()
                }

                Section {
                    if let active = store.activeTask {
                        ListTaskRow(task: active)
                    }
                    ForEach(openTasks) { task in
                        ListTaskRow(task: task)
                    }
                }

                if !doneTasks.isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $showDone) {
                            ForEach(doneTasks) { task in
                                ListTaskRow(task: task)
                            }
                        } label: {
                            Text("Biten · \(doneTasks.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .overlay {
                if store.activeTask == nil && openTasks.isEmpty && doneTasks.isEmpty {
                    ContentUnavailableView(
                        "Liste boş",
                        systemImage: "checklist",
                        description: Text("Yukarıya bir iş yaz ve Return'e bas.")
                    )
                }
            }
            .themedBackground()
            .navigationTitle("Yapılacaklar")
            .navigationDestination(for: String.self) { id in
                TaskDetailView(taskID: id)
            }
            // Opened from a notification tap.
            .navigationDestination(item: $store.openTaskID) { id in
                TaskDetailView(taskID: id)
            }
            .refreshable { await store.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ayarlar", systemImage: "gearshape") { showSettings = true }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }

    /// Open top-level work below the task in hand: paused first (they carry a note), then
    /// the rest. Repeating tasks stay in Bugün's "Günlük işler".
    private var openTasks: [TaskItem] {
        store.parkedTasks + store.inboxTasks
    }

    /// The last finished tasks, newest first.
    private var doneTasks: [TaskItem] {
        store.tasks.values
            .filter { $0.parentId == nil && $0.status == .done && $0.repeats == nil && $0.deletedAt == nil }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
            .prefix(20)
            .map { $0 }
    }
}

/// A text field at the top of the list: Return adds the line and keeps the keyboard up for
/// the next one. No area or date to pick; the area is guessed from earlier tasks.
private struct QuickAddRow: View {
    @Environment(AppStore.self) private var store
    @State private var title = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Yeni görev", text: $title)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(add)
                .frame(minHeight: 44)
            // Say it instead: tasks, steps, notes and reminders from one spoken note.
            Button {
                store.voiceRequest = VoiceRequest()
            } label: {
                Image(systemName: "mic.fill")
                    .font(.title3)
                    .foregroundStyle(Color.themeBrick)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sesli not")
        }
    }

    private func add() {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        title = ""
        focused = true
        Task { await store.capture(text) }
    }
}

/// One row of the list: a circle that finishes the task, the title, and the area symbol.
/// The task in hand shows a filled circle and its "Kaldığın yer" note under the title.
private struct ListTaskRow: View {
    @Environment(AppStore.self) private var store
    let task: TaskItem

    private var isDone: Bool { task.status == .done }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                Task {
                    if isDone {
                        await store.reopen(task)
                    } else {
                        await store.complete(task)
                    }
                }
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(circleColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(circleLabel)

            NavigationLink(value: task.id) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(task.title)
                            .strikethrough(isDone)
                            .foregroundStyle(isDone ? .secondary : .primary)
                        Spacer(minLength: 0)
                        if let area = store.area(task.areaId) {
                            Image(systemName: area.symbol)
                                .font(.caption)
                                .foregroundStyle(area.tint)
                                .accessibilityLabel("Alan: \(area.name)")
                        }
                    }
                    if task.status == .active || task.status == .parked,
                       let note = task.parkNote, !note.isEmpty {
                        ParkNoteText(note: note)
                            .lineLimit(2)
                    }
                }
            }
        }
        // The task in hand is set apart by a soft sage wash; nil keeps the list's own row.
        .listRowBackground(task.status == .active ? Color.themeSage.opacity(0.14) : nil)
        .taskSwipeActions(task)
        .accessibilityValue(rowValue)
    }

    private var circleLabel: String {
        isDone ? "\(task.title), yeniden aç" : "\(task.title), bitti olarak işaretle"
    }

    private var rowValue: String {
        task.status == .active ? "Elindeki iş" : ""
    }

    private var circleColor: Color {
        switch task.status {
        case .active: Color.themeSage
        case .done: Color.themeSage
        default: Color.secondary
        }
    }
}
