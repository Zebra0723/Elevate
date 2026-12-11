import Foundation
import SwiftUI

/// How urgent a to-do is: typed as !, !! or !!! when adding one.
enum TodoPriority: Int, Codable, CaseIterable, Comparable, Identifiable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    var id: Int { rawValue }

    static func < (a: TodoPriority, b: TodoPriority) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .none: return "None"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var marks: String { String(repeating: "!", count: rawValue) }

    var colour: Color {
        switch self {
        case .none: return Color.secondary
        case .low: return Color(red: 0.25, green: 0.6, blue: 1.0)
        case .medium: return Color(red: 1.0, green: 0.62, blue: 0.1)
        case .high: return Color(red: 1.0, green: 0.3, blue: 0.3)
        }
    }
}

/// "Every day", "every 2 weeks", "every weekday".
struct TodoRepeat: Codable, Equatable, Hashable {
    enum Unit: String, Codable, CaseIterable {
        case day
        case weekday
        case week
        case month
        case year
    }

    var unit: Unit
    var every: Int = 1

    static let presets: [TodoRepeat] = [
        TodoRepeat(unit: .day),
        TodoRepeat(unit: .weekday),
        TodoRepeat(unit: .week),
        TodoRepeat(unit: .week, every: 2),
        TodoRepeat(unit: .month),
        TodoRepeat(unit: .year),
    ]

    var label: String {
        let n = max(every, 1)
        switch unit {
        case .day: return n == 1 ? "Every day" : "Every \(n) days"
        case .weekday: return "Every weekday"
        case .week: return n == 1 ? "Every week" : n == 2 ? "Every 2 weeks" : "Every \(n) weeks"
        case .month: return n == 1 ? "Every month" : "Every \(n) months"
        case .year: return n == 1 ? "Every year" : "Every \(n) years"
        }
    }

    /// The next time it's due after `date`.
    func next(after date: Date, calendar: Calendar = .current) -> Date {
        let n = max(every, 1)
        switch unit {
        case .day:
            return calendar.date(byAdding: .day, value: n, to: date) ?? date
        case .weekday:
            var next = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            while calendar.isDateInWeekend(next) {
                next = calendar.date(byAdding: .day, value: 1, to: next) ?? next
            }
            return next
        case .week:
            return calendar.date(byAdding: .day, value: 7 * n, to: date) ?? date
        case .month:
            return calendar.date(byAdding: .month, value: n, to: date) ?? date
        case .year:
            return calendar.date(byAdding: .year, value: n, to: date) ?? date
        }
    }
}

/// One step of a bigger to-do.
struct TodoSubtask: Codable, Equatable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var done = false
}

/// A list of your own, like Personal or Chameleon.
struct TodoList: Codable, Equatable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// Index into `TodoPalette.lists`.
    var colour: Int = 0
}

struct TodoItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var notes = ""
    /// The day it's due (start of day), or the exact time when `hasTime`.
    var due: Date?
    var hasTime = false
    var priority: TodoPriority = .none
    var listID: UUID?
    var repeats: TodoRepeat?
    var subtasks: [TodoSubtask] = []
    var created = Date()
    var completed: Date?
    /// When the notch last reminded about it, so it only pops up once.
    var reminded: Date?
    /// The next copy made when a repeating to-do was ticked off.
    var nextID: UUID?

    init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        due: Date? = nil,
        hasTime: Bool = false,
        priority: TodoPriority = .none,
        listID: UUID? = nil,
        repeats: TodoRepeat? = nil,
        subtasks: [TodoSubtask] = [],
        created: Date = Date(),
        completed: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.due = due
        self.hasTime = hasTime
        self.priority = priority
        self.listID = listID
        self.repeats = repeats
        self.subtasks = subtasks
        self.created = created
        self.completed = completed
    }

    var isDone: Bool { completed != nil }

    enum CodingKeys: String, CodingKey {
        case id, title, notes, due, hasTime, priority, listID, repeats, subtasks, created, completed, reminded, nextID
    }

    /// Forgiving, so files from older and newer versions still open.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        hasTime = try c.decodeIfPresent(Bool.self, forKey: .hasTime) ?? false
        priority = (try? c.decodeIfPresent(TodoPriority.self, forKey: .priority)) ?? TodoPriority.none
        listID = try c.decodeIfPresent(UUID.self, forKey: .listID)
        repeats = try? c.decodeIfPresent(TodoRepeat.self, forKey: .repeats)
        subtasks = (try? c.decodeIfPresent([TodoSubtask].self, forKey: .subtasks)) ?? []
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        completed = try c.decodeIfPresent(Date.self, forKey: .completed)
        reminded = try c.decodeIfPresent(Date.self, forKey: .reminded)
        nextID = try c.decodeIfPresent(UUID.self, forKey: .nextID)
    }

    /// Late: past its time, or a day-only to-do from before today.
    func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due, !isDone else { return false }
        if hasTime { return due < now }
        return due < calendar.startOfDay(for: now)
    }

    /// Due today or earlier.
    func isForToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due else { return false }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return due < tomorrow
    }

    var doneSubtasks: Int { subtasks.filter(\.done).count }
}

/// A to-do reminder popping out of the notch.
struct TodoAlert: Equatable {
    let id: UUID
    let title: String
    let subtitle: String
    /// How many others came due at the same time.
    let more: Int
    let symbol: String
    let colour: Color
}

/// Everything saved in Todos.json.
struct TodoFile: Codable {
    var version = 1
    var items: [TodoItem] = []
    var lists: [TodoList] = []
}

/// Colours for lists.
enum TodoPalette {
    static let lists: [Color] = [
        Color(red: 0.36, green: 0.55, blue: 1.0),
        Color(red: 1.0, green: 0.42, blue: 0.62),
        Color(red: 0.62, green: 0.45, blue: 1.0),
        Color(red: 0.2, green: 0.78, blue: 0.55),
        Color(red: 1.0, green: 0.62, blue: 0.2),
        Color(red: 0.25, green: 0.78, blue: 0.9),
        Color(red: 0.95, green: 0.33, blue: 0.3),
        Color(red: 0.6, green: 0.62, blue: 0.68),
    ]

    static func list(_ index: Int) -> Color { lists[((index % lists.count) + lists.count) % lists.count] }

    static let today = Color(red: 1.0, green: 0.78, blue: 0.2)
    static let upcoming = Color(red: 1.0, green: 0.36, blue: 0.4)
    static let anytime = Color(red: 0.3, green: 0.62, blue: 1.0)
    static let done = Color(red: 0.3, green: 0.8, blue: 0.45)
    static let late = Color(red: 1.0, green: 0.36, blue: 0.36)
}

/// "Today", "Tomorrow 5 pm", "Friday", "20 Dec", always in British style.
enum TodoDates {
    static func label(_ due: Date, hasTime: Bool, now: Date = Date(), calendar: Calendar = .current) -> String {
        let day = dayLabel(due, now: now, calendar: calendar)
        return hasTime ? "\(day) \(time(due))" : day
    }

    static func dayLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2...6: return format("EEEE", date, calendar)
        default:
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            return format(sameYear ? "d MMM" : "d MMM yyyy", date, calendar)
        }
    }

    /// "5 pm", "5:30 pm".
    static func time(_ date: Date, calendar: Calendar = .current) -> String {
        let minute = calendar.component(.minute, from: date)
        return format(minute == 0 ? "h a" : "h:mm a", date, calendar).lowercased()
    }

    /// "Thursday 10 December".
    static func long(_ date: Date, calendar: Calendar = .current) -> String {
        format("EEEE d MMMM", date, calendar)
    }

    private static func format(_ pattern: String, _ date: Date, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
