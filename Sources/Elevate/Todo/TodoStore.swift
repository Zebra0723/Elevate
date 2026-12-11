import AppKit
import Foundation

/// The pages of the To-Do panel.
enum TodoSection: Hashable {
    case today
    case upcoming
    case anytime
    case done
    case list(UUID)
}

/// Your to-dos, saved in ~/Library/Application Support/Elevate/Todos.json.
@MainActor
final class TodoStore: ObservableObject {
    /// The app's to-dos. Snapshots swap in a store of made-up ones.
    static var shared = TodoStore(file: TodoStore.defaultFile)

    @Published private(set) var items: [TodoItem] = []
    @Published private(set) var lists: [TodoList] = []
    /// Couldn't read the file (it's kept aside as Todos-unreadable-….json).
    @Published private(set) var loadProblem: String?

    /// A to-do with a time has come due.
    var onDue: (@MainActor (TodoItem, _ more: Int) -> Void)?

    private let file: URL?
    private var saveTask: Task<Void, Never>?
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    static var defaultFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Elevate", isDirectory: true)
            .appendingPathComponent("Todos.json")
    }

    init(file: URL?) {
        self.file = file
        load()
    }

    /// Made-up to-dos, never saved.
    static func preview(items: [TodoItem], lists: [TodoList]) -> TodoStore {
        let store = TodoStore(file: nil)
        store.items = items
        store.lists = lists
        return store
    }

    /// Checks for due to-dos every 20 seconds and after the Mac wakes.
    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkDue() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkDue() }
        }
        checkDue()
    }

    // MARK: - Adding and changing

    /// Adds what was typed, reading dates, !priority and #lists out of it.
    @discardableResult
    func add(_ text: String, now: Date = Date(), list: UUID? = nil) -> TodoItem? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return add(TodoParser.parse(trimmed, now: now), list: list)
    }

    @discardableResult
    func add(_ parse: TodoParse, list: UUID? = nil) -> TodoItem {
        var item = TodoItem(
            title: parse.title,
            due: parse.due,
            hasTime: parse.hasTime,
            priority: parse.priority,
            listID: parse.listName.map { self.list(named: $0).id } ?? list,
            repeats: parse.repeats
        )
        item.created = Date()
        items.append(item)
        save()
        return item
    }

    func update(_ item: TodoItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var item = item
        // A new time means a new reminder.
        if item.due != items[index].due || item.hasTime != items[index].hasTime { item.reminded = nil }
        guard item != items[index] else { return }
        items[index] = item
        save()
    }

    /// Ticks it off (or back on). A repeating to-do makes its next one.
    func toggle(_ id: UUID, now: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if items[index].isDone {
            items[index].completed = nil
            // Undo the copy made when it was ticked, if it's untouched.
            if let nextID = items[index].nextID, let next = items.firstIndex(where: { $0.id == nextID }),
               !items[next].isDone, items[next].subtasks.allSatisfy({ !$0.done }) {
                items.remove(at: next)
            }
            if let fixed = items.firstIndex(where: { $0.id == id }) { items[fixed].nextID = nil }
        } else {
            items[index].completed = now
            if let rule = items[index].repeats, let due = items[index].due {
                var next = items[index]
                next.id = UUID()
                next.completed = nil
                next.reminded = nil
                next.nextID = nil
                next.created = now
                next.subtasks = next.subtasks.map { TodoSubtask(id: $0.id, title: $0.title, done: false) }
                next.due = Self.nextDue(after: due, rule: rule, hasTime: next.hasTime, now: now)
                items[index].nextID = next.id
                items.append(next)
            }
        }
        save()
    }

    /// After a late repeating to-do is done, the next one is still ahead.
    static func nextDue(after due: Date, rule: TodoRepeat, hasTime: Bool, now: Date, calendar: Calendar = .current) -> Date {
        let floor = hasTime ? now : calendar.startOfDay(for: now)
        var next = rule.next(after: due, calendar: calendar)
        var guardCount = 0
        while next <= floor, guardCount < 5_000 {
            next = rule.next(after: next, calendar: calendar)
            guardCount += 1
        }
        return next
    }

    func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    /// Moves a to-do to another day, keeping its time.
    func move(_ id: UUID, toDay day: Date?, calendar: Calendar = .current) {
        guard var item = items.first(where: { $0.id == id }) else { return }
        if let day {
            let start = calendar.startOfDay(for: day)
            if item.hasTime, let due = item.due {
                let parts = calendar.dateComponents([.hour, .minute], from: due)
                item.due = calendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: start)
            } else {
                item.due = start
            }
        } else {
            item.due = nil
            item.hasTime = false
        }
        update(item)
    }

    func toggleSubtask(_ subtask: UUID, in id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              let step = items[index].subtasks.firstIndex(where: { $0.id == subtask }) else { return }
        items[index].subtasks[step].done.toggle()
        save()
    }

    func clearDone() {
        items.removeAll { $0.isDone }
        save()
    }

    // MARK: - Lists

    /// The list with this name, made if it's new.
    func list(named name: String) -> TodoList {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let existing = lists.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return existing
        }
        let list = TodoList(name: trimmed, colour: lists.count)
        lists.append(list)
        save()
        return list
    }

    func list(_ id: UUID?) -> TodoList? {
        guard let id else { return nil }
        return lists.first { $0.id == id }
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[index].name = trimmed
        save()
    }

    /// Removes the list; its to-dos stay, in no list.
    func deleteList(_ id: UUID) {
        lists.removeAll { $0.id == id }
        for index in items.indices where items[index].listID == id {
            items[index].listID = nil
        }
        save()
    }

    // MARK: - Reading

    func items(in section: TodoSection, now: Date = Date(), calendar: Calendar = .current) -> [TodoItem] {
        let open = items.filter { !$0.isDone }
        switch section {
        case .today:
            return open.filter { $0.isForToday(now: now, calendar: calendar) }.sorted { a, b in
                let lateA = a.isOverdue(now: now, calendar: calendar)
                let lateB = b.isOverdue(now: now, calendar: calendar)
                if lateA != lateB { return lateA }
                return Self.ordered(a, b)
            }
        case .upcoming:
            return open.filter { $0.due != nil && !$0.isForToday(now: now, calendar: calendar) }.sorted(by: Self.ordered)
        case .anytime:
            return open.filter { $0.due == nil }.sorted { a, b in
                if a.priority != b.priority { return a.priority > b.priority }
                return a.created < b.created
            }
        case .done:
            return items.filter(\.isDone).sorted { ($0.completed ?? .distantPast) > ($1.completed ?? .distantPast) }
        case .list(let id):
            return open.filter { $0.listID == id }.sorted(by: Self.ordered)
        }
    }

    func count(_ section: TodoSection, now: Date = Date()) -> Int {
        items(in: section, now: now).count
    }

    /// Done today, for the ring at the top.
    func doneToday(now: Date = Date(), calendar: Calendar = .current) -> Int {
        items.filter { item in
            guard let completed = item.completed else { return false }
            return calendar.isDate(completed, inSameDayAs: now)
        }.count
    }

    func search(_ text: String) -> [TodoItem] {
        let query = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return items.filter { !$0.isDone && ($0.title.lowercased().contains(query) || $0.notes.lowercased().contains(query)) }
            .sorted(by: Self.ordered)
    }

    /// Soonest first; then the most urgent; then the oldest.
    static func ordered(_ a: TodoItem, _ b: TodoItem) -> Bool {
        switch (a.due, b.due) {
        case let (x?, y?) where x != y: return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        if a.priority != b.priority { return a.priority > b.priority }
        return a.created < b.created
    }

    // MARK: - Reminders

    func checkDue(now: Date = Date()) {
        let due = items.filter { item in
            guard !item.isDone, item.hasTime, item.reminded == nil, let at = item.due else { return false }
            // Not ones that were due long ago (say, while the Mac was off for a week).
            return at <= now && at > now.addingTimeInterval(-12 * 3600)
        }.sorted(by: Self.ordered)
        guard let first = due.first else { return }
        for item in due {
            if let index = items.firstIndex(where: { $0.id == item.id }) { items[index].reminded = now }
        }
        save()
        onDue?(first, due.count - 1)
    }

    // MARK: - Saving

    private func load() {
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let data = try Data(contentsOf: file)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let saved = try decoder.decode(TodoFile.self, from: data)
            items = saved.items
            lists = saved.lists
        } catch {
            // Never overwrite a file that couldn't be read: put it aside.
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = file.deletingLastPathComponent().appendingPathComponent("Todos-unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: file, to: aside)
            loadProblem = "Couldn't read your to-dos, so they were kept aside as \(aside.lastPathComponent)."
        }
    }

    /// Saves shortly after the last change.
    private func save() {
        guard file != nil else { return }
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes straight away (also when Elevate quits).
    func saveNow() {
        saveTask?.cancel()
        guard let file else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try encoder.encode(TodoFile(items: items, lists: lists))
            try data.write(to: file, options: .atomic)
        } catch {
            NSLog("Elevate: couldn't save to-dos: \(error.localizedDescription)")
        }
    }
}
