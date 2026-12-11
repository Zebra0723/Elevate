import Foundation

/// Made-up to-dos for snapshots, on a Thursday afternoon.
enum SampleTodos {
    static let personal = TodoList(name: "Personal", colour: 0)
    static let work = TodoList(name: "Work", colour: 1)
    static let health = TodoList(name: "Health", colour: 3)

    /// Thursday 10 December 2026, 2:20 pm, in this Mac's time zone.
    static var now: Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 14, minute: 20)) ?? Date()
    }

    /// The essay, opened up for editing in one snapshot.
    static let essayID = UUID()

    static func lists() -> [TodoList] { [personal, work, health] }

    static func items() -> [TodoItem] {
        let calendar = Calendar.current
        let now = now
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: today) ?? today
        }
        func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day(offset)) ?? day(offset)
        }
        let created = day(-3)

        return [
            // Late
            TodoItem(title: "Reply to Sam about Saturday", due: day(-1), priority: .medium, listID: personal.id, created: created),
            TodoItem(title: "Post the returns parcel", due: at(0, 11), hasTime: true, created: created),
            // Today
            TodoItem(title: "Pay rent", due: day(0), priority: .high, repeats: TodoRepeat(unit: .month), created: created),
            TodoItem(
                id: essayID,
                title: "Finish history essay",
                notes: "1,500 words, cite at least four sources",
                due: day(0),
                priority: .high,
                listID: work.id,
                subtasks: [
                    TodoSubtask(title: "Introduction", done: true),
                    TodoSubtask(title: "Two main arguments", done: true),
                    TodoSubtask(title: "Conclusion"),
                    TodoSubtask(title: "Bibliography"),
                ],
                created: created
            ),
            TodoItem(title: "Call mum", due: at(0, 17), hasTime: true, listID: personal.id, created: created),
            TodoItem(title: "Gym", due: at(0, 18, 30), hasTime: true, listID: health.id, repeats: TodoRepeat(unit: .weekday), created: created),
            // Upcoming
            TodoItem(title: "Team call", due: at(1, 10), hasTime: true, listID: work.id, created: created),
            TodoItem(title: "Tennis practice", due: at(2, 10), hasTime: true, listID: health.id, repeats: TodoRepeat(unit: .week), created: created),
            TodoItem(title: "Book flights for Easter", due: day(3), priority: .low, listID: personal.id, created: created),
            TodoItem(title: "Dentist", due: at(4, 15, 30), hasTime: true, listID: health.id, created: created),
            TodoItem(title: "Renew passport", due: day(26), listID: personal.id, created: created),
            // Anytime
            TodoItem(title: "Buy sun cream", created: created),
            TodoItem(title: "Read Project Hail Mary", listID: personal.id, created: day(-2)),
            TodoItem(title: "Sort out the photo library", priority: .low, created: day(-1)),
            // Done
            TodoItem(title: "Morning run", due: at(0, 7, 30), hasTime: true, listID: health.id, created: created, completed: at(0, 8, 10)),
            TodoItem(title: "Email the landlord", due: day(0), created: created, completed: at(0, 9, 45)),
            TodoItem(title: "Order new tennis strings", due: day(-1), listID: health.id, created: created, completed: at(-1, 19, 5)),
        ]
    }

    @MainActor
    static func store() -> TodoStore {
        TodoStore.preview(items: items(), lists: lists())
    }
}
