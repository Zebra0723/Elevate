import SwiftUI

/// A heading and its to-dos ("Late", "Tomorrow", …).
struct TodoGroup: Identifiable {
    let id: String
    let title: String?
    let tint: Color
    let items: [TodoItem]
}

/// What the quick-add field understood, as little chips.
struct TodoChip: Identifiable, Hashable {
    let symbol: String
    let text: String
    let tint: Color
    /// Not typed: where it goes when nothing is said (Today, Anytime).
    var implied = false

    var id: String { symbol + text }
}

/// "Done: Call mum · Undo".
struct TodoToast: Equatable {
    enum Undo: Equatable {
        case untick(UUID)
        case remove(UUID)
    }

    let id = UUID()
    let symbol: String
    let tint: Color
    let text: String
    let undo: Undo
}

/// The To-Do panel's state: the page, what's typed, what's open for editing.
@MainActor
final class TodoViewModel: ObservableObject {
    let store: TodoStore

    @Published var section: TodoSection = .today
    @Published var draft = ""
    /// The to-do opened for editing.
    @Published var expanded: UUID?
    /// Just added: glows for a moment.
    @Published var highlighted: UUID?
    @Published var toast: TodoToast?
    @Published private(set) var focusToken = 0

    /// Asks the panel to close.
    var onClose: (@MainActor () -> Void)?
    /// Pinned for snapshots.
    var fixedNow: Date?
    var now: Date { fixedNow ?? Date() }

    private var toastTask: Task<Void, Never>?
    private var highlightTask: Task<Void, Never>?

    init(store: TodoStore) {
        self.store = store
    }

    // MARK: - Opening and closing

    func prepare(section: TodoSection?) {
        if let section { self.section = section }
        expanded = nil
    }

    func closed() {
        expanded = nil
        toast = nil
    }

    func focus() {
        focusToken += 1
    }

    func select(_ section: TodoSection) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            self.section = section
            expanded = nil
        }
    }

    /// esc: stop editing, then clear what's typed. False when there was
    /// nothing to do, so the panel closes.
    func escape() -> Bool {
        if expanded != nil {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { expanded = nil }
            focus()
            return true
        }
        if !draft.isEmpty {
            draft = ""
            return true
        }
        return false
    }

    func toggleExpanded(_ id: UUID) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            expanded = expanded == id ? nil : id
        }
    }

    // MARK: - Header

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 0..<5: return "Still up?"
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    var summary: String {
        let today = store.items(in: .today, now: now)
        let late = today.filter { $0.isOverdue(now: now) }.count
        if today.isEmpty {
            return store.doneToday(now: now) > 0 ? "All done for today" : "Nothing due today"
        }
        var text = today.count == 1 ? "1 thing to do" : "\(today.count) things to do"
        if late > 0 { text += " · \(late) late" }
        return text
    }

    var accent: Color {
        switch section {
        case .today: return TodoPalette.today
        case .upcoming: return TodoPalette.upcoming
        case .anytime: return TodoPalette.anytime
        case .done: return TodoPalette.done
        case .list(let id): return TodoPalette.list(store.list(id)?.colour ?? 0)
        }
    }

    var title: String {
        switch section {
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .anytime: return "Anytime"
        case .done: return "Done"
        case .list(let id): return store.list(id)?.name ?? "List"
        }
    }

    // MARK: - Adding

    var draftParse: TodoParse? {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return TodoParser.parse(text, now: now)
    }

    /// When a to-do typed on this page goes, if it doesn't say.
    private var defaultDue: Date? {
        let calendar = Calendar.current
        switch section {
        case .today: return calendar.startOfDay(for: now)
        case .upcoming: return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        default: return nil
        }
    }

    var draftChips: [TodoChip] {
        guard let parse = draftParse else { return [] }
        var chips: [TodoChip] = []
        if let due = parse.due {
            let late = due < now && (parse.hasTime || due < Calendar.current.startOfDay(for: now))
            chips.append(TodoChip(
                symbol: parse.hasTime ? "clock.fill" : "calendar",
                text: TodoDates.label(due, hasTime: parse.hasTime, now: now),
                tint: late ? TodoPalette.late : TodoPalette.today
            ))
        } else if let due = defaultDue {
            chips.append(TodoChip(symbol: "calendar", text: TodoDates.dayLabel(due, now: now), tint: TodoPalette.today, implied: true))
        } else {
            chips.append(TodoChip(symbol: "tray.fill", text: "Anytime", tint: TodoPalette.anytime, implied: true))
        }
        if let rule = parse.repeats {
            chips.append(TodoChip(symbol: "repeat", text: rule.label, tint: Color(red: 0.35, green: 0.85, blue: 0.85)))
        }
        if parse.priority != .none {
            chips.append(TodoChip(symbol: "flag.fill", text: parse.priority.label, tint: parse.priority.colour))
        }
        if let name = parse.listName {
            let existing = store.lists.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            chips.append(TodoChip(
                symbol: "number",
                text: existing?.name ?? "\(name) (new list)",
                tint: TodoPalette.list(existing?.colour ?? store.lists.count)
            ))
        } else if case .list(let id) = section, let list = store.list(id) {
            chips.append(TodoChip(symbol: "number", text: list.name, tint: TodoPalette.list(list.colour), implied: true))
        }
        return chips
    }

    func submit() {
        guard var parse = draftParse else { return }
        var list: UUID?
        if parse.due == nil { parse.due = defaultDue }
        if case .list(let id) = section { list = id }
        let item = store.add(parse, list: list)
        draft = ""
        Haptics.tap()
        highlight(item.id)
        // Landed on another page: say where, so it doesn't seem to vanish.
        let home = page(of: item)
        if home != section {
            let when = item.due.map { " · " + TodoDates.label($0, hasTime: item.hasTime, now: now) } ?? ""
            show(TodoToast(
                symbol: "plus.circle.fill",
                tint: TodoPalette.anytime,
                text: "Added to \(pageName(home))\(when)",
                undo: .remove(item.id)
            ))
        }
    }

    /// Where a to-do shows up.
    func page(of item: TodoItem) -> TodoSection {
        if item.isDone { return .done }
        if case .list(let id) = section, item.listID == id { return section }
        guard item.due != nil else { return .anytime }
        return item.isForToday(now: now) ? .today : .upcoming
    }

    private func pageName(_ page: TodoSection) -> String {
        switch page {
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .anytime: return "Anytime"
        case .done: return "Done"
        case .list(let id): return store.list(id)?.name ?? "the list"
        }
    }

    // MARK: - Ticking off

    func toggle(_ item: TodoItem) {
        let wasDone = item.isDone
        store.toggle(item.id, now: now)
        if expanded == item.id { expanded = nil }
        if !wasDone {
            show(TodoToast(symbol: "checkmark.circle.fill", tint: TodoPalette.done, text: "Done: \(item.title)", undo: .untick(item.id)))
        }
    }

    /// Ticks a to-do off once its tick has had a moment to show. Only the
    /// id goes into the delayed task: capturing the whole to-do there made
    /// the compiler hang.
    func toggleSoon(_ id: UUID) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            self?.toggleAnimated(id)
        }
    }

    func toggleAnimated(_ id: UUID) {
        guard let item = store.items.first(where: { $0.id == id }) else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { toggle(item) }
    }

    func undoToast() {
        guard let toast else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            switch toast.undo {
            case .untick(let id): store.toggle(id, now: now)
            case .remove(let id): store.delete(id)
            }
            self.toast = nil
        }
    }

    func delete(_ item: TodoItem) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            if expanded == item.id { expanded = nil }
            store.delete(item.id)
        }
    }

    private func show(_ toast: TodoToast) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { self.toast = toast }
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self.toast = nil }
        }
    }

    private func highlight(_ id: UUID) {
        highlighted = id
        highlightTask?.cancel()
        highlightTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) { self.highlighted = nil }
        }
    }

    // MARK: - Lists of to-dos

    func count(_ section: TodoSection) -> Int {
        store.count(section, now: now)
    }

    func groups() -> [TodoGroup] {
        let calendar = Calendar.current
        switch section {
        case .today:
            let all = store.items(in: .today, now: now)
            let late = all.filter { $0.isOverdue(now: now) }
            let rest = all.filter { !$0.isOverdue(now: now) }
            var out: [TodoGroup] = []
            if !late.isEmpty { out.append(TodoGroup(id: "late", title: "Late", tint: TodoPalette.late, items: late)) }
            if !rest.isEmpty {
                out.append(TodoGroup(id: "today", title: late.isEmpty ? nil : "Today", tint: TodoPalette.today, items: rest))
            }
            return out
        case .upcoming:
            return grouped(store.items(in: .upcoming, now: now), tint: TodoPalette.upcoming) { item in
                calendar.startOfDay(for: item.due ?? now)
            }
        case .done:
            return grouped(store.items(in: .done, now: now), tint: TodoPalette.done) { item in
                calendar.startOfDay(for: item.completed ?? now)
            }
        case .anytime, .list:
            let items = store.items(in: section, now: now)
            return items.isEmpty ? [] : [TodoGroup(id: "all", title: nil, tint: accent, items: items)]
        }
    }

    /// Runs of to-dos on the same day, under that day.
    private func grouped(_ items: [TodoItem], tint: Color, day: (TodoItem) -> Date) -> [TodoGroup] {
        var out: [TodoGroup] = []
        var current: (day: Date, items: [TodoItem])?
        for item in items {
            let date = day(item)
            if let run = current, run.day == date {
                current?.items.append(item)
            } else {
                if let run = current { out.append(group(run.day, run.items, tint)) }
                current = (date, [item])
            }
        }
        if let run = current { out.append(group(run.day, run.items, tint)) }
        return out
    }

    private func group(_ day: Date, _ items: [TodoItem], _ tint: Color) -> TodoGroup {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: day).day ?? 0
        let label = abs(days) <= 1 || (2...6).contains(days)
            ? TodoDates.dayLabel(day, now: now)
            : TodoDates.long(day)
        return TodoGroup(id: "\(day.timeIntervalSince1970)", title: label, tint: tint, items: items)
    }
}
