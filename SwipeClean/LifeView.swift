import SwiftUI
import EventKit
import UIKit

private enum LifeError: LocalizedError {
    case unavailable, changed
    var errorDescription: String? {
        switch self {
        case .unavailable: AppLanguage.localized("Full calendar or reminders access is required")
        case .changed: AppLanguage.localized("An item changed. Refresh and review again.")
        }
    }
}
private struct LifeEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let calendar: String
    let duplicateKey: String
}
private struct LifeReminder: Identifiable {
    let id: String
    let title: String
    let calendar: String
    let completed: Bool
    let due: Date?
}
@MainActor private final class LifeStore: ObservableObject {
    private let store = EKEventStore()
    @Published var events: [LifeEvent] = []
    @Published var reminders: [LifeReminder] = []
    @Published var eventStatus = EKEventStore.authorizationStatus(for: .event)
    @Published var reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
    @Published var error: String?
    @Published var busy = false
    var eventsAllowed: Bool { eventStatus == .fullAccess }
    var remindersAllowed: Bool { reminderStatus == .fullAccess }
    func request(_ type: EKEntityType) async {
        do {
            if type == .event { _ = try await store.requestFullAccessToEvents() }
            else { _ = try await store.requestFullAccessToReminders() }
            await reload()
        } catch { self.error = error.localizedDescription }
    }
    private func eligible(_ event: EKEvent) -> Bool {
        event.calendar.allowsContentModifications && !event.hasRecurrenceRules && !event.isDetached && !event.hasAttendees && event.organizer == nil
    }
    private func snapshot(_ event: EKEvent) -> LifeEvent? {
        guard eligible(event), let id = event.eventIdentifier, let start = event.startDate, let end = event.endDate else { return nil }
        let title = event.title ?? ""
        // Duplicates are suggestions within the same calendar and time slot.
        let key = [event.calendar.calendarIdentifier, title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), String(start.timeIntervalSince1970), String(end.timeIntervalSince1970), event.isAllDay ? "1" : "0"].joined(separator: "|")
        return LifeEvent(id: id, title: title, start: start, end: end, calendar: event.calendar.title, duplicateKey: key)
    }
    func reload() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        eventStatus = EKEventStore.authorizationStatus(for: .event)
        reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
        if eventsAllowed {
            let now = Date()
            let start = Calendar.current.date(byAdding: .year, value: -2, to: now) ?? now
            let end = Calendar.current.date(byAdding: .year, value: 1, to: now) ?? now
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            var seen = Set<String>()
            events = store.events(matching: predicate).compactMap(snapshot).filter { seen.insert($0.id).inserted }.sorted { $0.start < $1.start }
        } else { events = [] }
        if remindersAllowed {
            let predicate = store.predicateForReminders(in: nil)
            let values: [EKReminder] = await withCheckedContinuation { continuation in
                store.fetchReminders(matching: predicate) { values in continuation.resume(returning: values ?? []) }
            }
            reminders = values.filter { $0.calendar.allowsContentModifications && !$0.hasRecurrenceRules }.map {
                LifeReminder(id: $0.calendarItemIdentifier, title: $0.title ?? "", calendar: $0.calendar.title, completed: $0.isCompleted, due: $0.dueDateComponents?.date)
            }
        } else { reminders = [] }
    }
    var duplicateEvents: [LifeEvent] {
        let groups = Dictionary(grouping: events, by: \.duplicateKey)
        return groups.values.filter { $0.count > 1 }.flatMap { $0 }.sorted {
            $0.duplicateKey == $1.duplicateKey ? $0.id < $1.id : $0.start < $1.start
        }
    }
    var completed: [LifeReminder] { reminders.filter(\.completed) }
    var overdue: [LifeReminder] {
        reminders.filter { !$0.completed && ($0.due.map { $0 < Date() } ?? false) }
    }
    func removeEvents(_ selected: [LifeEvent]) throws {
        guard eventsAllowed, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw LifeError.unavailable }
        let verified = try selected.map { saved -> EKEvent in
            guard let current = store.event(withIdentifier: saved.id), let value = snapshot(current),
                  value.duplicateKey == saved.duplicateKey, value.title == saved.title else { throw LifeError.changed }
            return current
        }
        do {
            for item in verified { try store.remove(item, span: .thisEvent, commit: false) }
            try store.commit()
        } catch { store.reset(); throw error }
    }
    func removeReminders(_ selected: [LifeReminder]) throws {
        guard remindersAllowed, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { throw LifeError.unavailable }
        let verified = try selected.map { saved -> EKReminder in
            guard let item = store.calendarItem(withIdentifier: saved.id) as? EKReminder,
                  item.calendar.allowsContentModifications, !item.hasRecurrenceRules, item.isCompleted == saved.completed,
                  (item.title ?? "") == saved.title, item.dueDateComponents?.date == saved.due else { throw LifeError.changed }
            return item
        }
        do {
            for item in verified { try store.remove(item, commit: false) }
            try store.commit()
        } catch { store.reset(); throw error }
    }
}
struct LifeView: View {
    @StateObject private var model = LifeStore()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showEvents = false
    @State private var duplicates = false
    @State private var reminderMode: ReminderMode?
    private enum ReminderMode: String, Identifiable { case completed, overdue; var id: String { rawValue } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if model.eventsAllowed {
                        LabeledContent("Reviewable events", value: model.events.count.formatted())
                        Button { duplicates = false; showEvents = true } label: { Label("Swipe calendar events", systemImage: "calendar") }
                        Button { duplicates = true; showEvents = true } label: {
                            HStack { Label("Possible duplicate events", systemImage: "calendar.badge.exclamationmark"); Spacer(); Text(model.duplicateEvents.count.formatted()).foregroundStyle(.secondary) }
                        }
                        Text("Reviews the past two years and next year. Recurring, invited and read-only events are excluded.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("Allow calendar access") { request(.event, status: model.eventStatus) }
                    }
                } header: { Text("Calendar") }
                Section {
                    if model.remindersAllowed {
                        Button { reminderMode = .completed } label: {
                            HStack { Label("Completed reminders", systemImage: "checkmark.circle"); Spacer(); Text(model.completed.count.formatted()).foregroundStyle(.secondary) }
                        }
                        Button { reminderMode = .overdue } label: {
                            HStack { Label("Overdue reminders", systemImage: "clock.badge.exclamationmark"); Spacer(); Text(model.overdue.count.formatted()).foregroundStyle(.secondary) }
                        }
                        Text("Only editable reminders are shown. Overdue tasks may still matter; review before removing.").font(.caption).foregroundStyle(.secondary)
                    } else { Button("Allow reminders access") { request(.reminder, status: model.reminderStatus) } }
                } header: { Text("Reminders") }
                if model.busy { ProgressView() }
            }.navigationTitle("Life organizer").toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button { Task { await model.reload() } } label: { Image(systemName: "arrow.clockwise") }.disabled(model.busy).accessibilityLabel("Scan again") }
            }
            .task { await model.reload() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.reload() } } }
            .sheet(isPresented: $showEvents) {
                EventSwipe(model: model, items: duplicates ? model.duplicateEvents : model.events, duplicates: duplicates)
            }
            .sheet(item: $reminderMode) { mode in
                ReminderReview(model: model, items: mode == .completed ? model.completed : model.overdue, completed: mode == .completed)
            }
            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }
    }
    private func request(_ type: EKEntityType, status: EKAuthorizationStatus) {
        if status == .notDetermined || status == .writeOnly { Task { await model.request(type) } }
        else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
private struct EventSwipe: View {
    @ObservedObject var model: LifeStore
    let items: [LifeEvent]
    let duplicates: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var marked = Set<String>()
    @State private var offset: CGFloat = 0
    @State private var confirm = false
    @State private var review = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                ProgressView(value: Double(index), total: Double(max(1, items.count)))
                if index < items.count {
                    let item = items[index]
                    VStack(spacing: 12) {
                        Image(systemName: "calendar").font(.system(size: 64)).foregroundStyle(DustletBrand.indigo)
                        Text(item.title.isEmpty ? AppLanguage.localized("Untitled event") : item.title).font(.title.bold()).multilineTextAlignment(.center)
                        Text(item.start, format: .dateTime.day().month().year().hour().minute())
                        Text(item.calendar).foregroundStyle(.secondary)
                    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 26))
                        .offset(x: offset).rotationEffect(.degrees(reduceMotion ? 0 : Double(offset/35)))
                        .gesture(DragGesture(minimumDistance: 18).onChanged { offset = $0.translation.width }.onEnded { value in
                            if value.translation.width < -85 { next(true) }
                            else if value.translation.width > 85 { next(false) }
                            else { withAnimation(.spring) { offset = 0 } }
                        })
                    HStack {
                        Button("Delete", role: .destructive) { next(true) }.buttonStyle(.bordered)
                        Spacer()
                        Button("Keep") { next(false) }.buttonStyle(.borderedProminent)
                    }
                } else { ContentUnavailableView("All caught up!", systemImage: "checkmark.seal") }
                if index > 0 { Button("Undo") { index -= 1; marked.remove(items[index].id) } }
                Button("Review \(marked.count) items") { review = true }.buttonStyle(.borderedProminent).disabled(marked.isEmpty)
            }.padding().navigationTitle(duplicates ? "Possible duplicate events" : "Swipe calendar events")
                .toolbar { Button("Done") { dismiss() } }
                .sheet(isPresented: $review) {
                    NavigationStack {
                        List {
                            ForEach(items.filter { marked.contains($0.id) }) { item in
                                Button { marked.remove(item.id) } label: {
                                    VStack(alignment: .leading) { Label(item.title, systemImage: "minus.circle"); Text(item.start, style: .date).font(.caption) }
                                }
                            }
                            Button("Remove selected events", role: .destructive) { confirm = true }.disabled(marked.isEmpty)
                        }.navigationTitle("Review deletion list").toolbar { Button("Done") { review = false } }
                            .confirmationDialog("Remove selected events?", isPresented: $confirm, titleVisibility: .visible) {
                                Button("Remove selected events", role: .destructive) {
                                    do {
                                        try model.removeEvents(items.filter { marked.contains($0.id) })
                                        marked.removeAll(); review = false
                                        Task { await model.reload() }
                                        dismiss()
                                    } catch { model.error = error.localizedDescription }
                                }
                                Button("Cancel", role: .cancel) {}
                            }
                            .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
                    }
                }
        }
    }
    private func next(_ delete: Bool) {
        guard index < items.count else { return }
        if delete { marked.insert(items[index].id) }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { index += 1; offset = 0 }
    }
}
private struct ReminderReview: View {
    @ObservedObject var model: LifeStore
    let items: [LifeReminder]
    let completed: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<String>()
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty { ContentUnavailableView("All caught up!", systemImage: "checkmark.seal") }
                ForEach(items) { item in
                    Button {
                        if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(DustletBrand.indigo)
                            VStack(alignment: .leading) {
                                Text(item.title.isEmpty ? AppLanguage.localized("Untitled reminder") : item.title).foregroundStyle(.primary)
                                Text(item.calendar).font(.caption).foregroundStyle(.secondary)
                                if let due = item.due { Text(due, style: .date).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }.buttonStyle(.plain)
                }
                Button("Remove selected reminders", role: .destructive) { confirm = true }.disabled(selected.isEmpty)
            }.navigationTitle(completed ? "Completed reminders" : "Overdue reminders").toolbar { Button("Done") { dismiss() } }
                .confirmationDialog("Remove selected reminders?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Remove selected reminders", role: .destructive) {
                        do {
                            try model.removeReminders(items.filter { selected.contains($0.id) })
                            Task { await model.reload() }; dismiss()
                        } catch { model.error = error.localizedDescription }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .alert("Operation failed", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        }
    }
}
