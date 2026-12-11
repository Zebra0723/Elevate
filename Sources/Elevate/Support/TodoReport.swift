import Foundation

/// `Elevate --todo-report --now <ISO date>`: runs typed to-dos through the
/// parser and checks what comes out, plus repeats and saving. Times are in
/// UTC so the answers don't depend on the Mac's time zone.
@MainActor
enum TodoReport {
    private struct Case {
        let text: String
        var title: String? = nil
        /// "none", "2026-12-11" or "2026-12-11 17:00".
        var due: String? = nil
        var priority: TodoPriority? = nil
        /// "none" or the list's name.
        var list: String? = nil
        /// "none" or the repeat's label.
        var repeats: String? = nil
    }

    /// Written for Thursday 10 December 2026, 2 pm.
    private static let cases: [Case] = [
        Case(text: "Call mum tomorrow 5pm !!", title: "Call mum", due: "2026-12-11 17:00", priority: .medium),
        Case(text: "remind me to pay rent on the 1st every month", title: "Pay rent", due: "2027-01-01", repeats: "Every month"),
        Case(text: "Dentist 20 Dec 3:30pm #Health", title: "Dentist", due: "2026-12-20 15:30", list: "Health"),
        Case(text: "Submit essay friday", title: "Submit essay", due: "2026-12-11"),
        Case(text: "Team call next monday at 10", title: "Team call", due: "2026-12-14 10:00"),
        Case(text: "Gym every weekday at 7am", title: "Gym", due: "2026-12-11 07:00", repeats: "Every weekday"),
        Case(text: "Water plants every 2 days", title: "Water plants", due: "2026-12-10", repeats: "Every 2 days"),
        Case(text: "Tennis practice every saturday 10am", title: "Tennis practice", due: "2026-12-12 10:00", repeats: "Every week"),
        Case(text: "Bins out every tuesday evening", title: "Bins out", due: "2026-12-15 18:00", repeats: "Every week"),
        Case(text: "Standup every weekday morning", title: "Standup", due: "2026-12-11 09:00", repeats: "Every weekday"),
        Case(text: "Send invoice in 3 days", title: "Send invoice", due: "2026-12-13"),
        Case(text: "Check oven in 20 minutes", title: "Check oven", due: "2026-12-10 14:20"),
        Case(text: "Call the bank in 2 hours", title: "Call the bank", due: "2026-12-10 16:00"),
        Case(text: "Ring Sam tonight", title: "Ring Sam", due: "2026-12-10 20:00"),
        Case(text: "Book flights this weekend", title: "Book flights", due: "2026-12-12"),
        Case(text: "Plan party next week !", title: "Plan party", due: "2026-12-14", priority: .low),
        Case(text: "Renew passport 5/1", title: "Renew passport", due: "2027-01-05"),
        Case(text: "Pick up parcel at 4", title: "Pick up parcel", due: "2026-12-10 16:00"),
        Case(text: "Pick up kids at 3:15", title: "Pick up kids", due: "2026-12-10 15:15"),
        Case(text: "Alarm check 06:30", title: "Alarm check", due: "2026-12-11 06:30"),
        Case(text: "Email boss at 9", title: "Email boss", due: "2026-12-11 09:00"),
        Case(text: "Buy sun cream", title: "Buy sun cream", due: "none", priority: TodoPriority.none, list: "none", repeats: "none"),
        Case(text: "iPhone case for Sam", title: "iPhone case for Sam", due: "none"),
        Case(text: "Finish report by end of month p1", title: "Finish report", due: "2026-12-31", priority: .high),
        Case(text: "Morning run tomorrow morning", title: "Morning run", due: "2026-12-11 09:00"),
        Case(text: "Call grandma sunday afternoon", title: "Call grandma", due: "2026-12-13 14:00"),
        Case(text: "Meeting 14:30", title: "Meeting", due: "2026-12-10 14:30"),
        Case(text: "Fix issue #42", title: "Fix issue #42", due: "none", list: "none"),
        Case(text: "Hand in homework the day after tomorrow", title: "Hand in homework", due: "2026-12-12"),
        Case(text: "Order shells in a couple of weeks", title: "Order shells", due: "2026-12-24"),
        Case(text: "Birthday 30/2", title: "Birthday 30/2", due: "none"),
        Case(text: "Dinner with Ella 7.30pm", title: "Dinner with Ella", due: "2026-12-10 19:30"),
        Case(text: "Lunch with Maya at noon thursday", title: "Lunch with Maya", due: "2026-12-17 12:00"),
        Case(text: "may the force", title: "May the force", due: "none"),
        Case(text: "Feed cat every morning", title: "Feed cat", due: "2026-12-11 09:00", repeats: "Every day"),
        Case(text: "in half an hour stretch", title: "Stretch", due: "2026-12-10 14:30"),
        Case(text: "Buy 2 tickets for May 3", title: "Buy 2 tickets", due: "2027-05-03"),
        Case(text: "Haircut next sat", title: "Haircut", due: "2026-12-19"),
        Case(text: "Submit form by fri", title: "Submit form", due: "2026-12-11"),
        Case(text: "Mum's birthday 24th December", title: "Mum's birthday", due: "2026-12-24"),
        Case(text: "Party Dec 24 2027", title: "Party", due: "2027-12-24"),
        Case(text: "Rent due on 15th", title: "Rent", due: "2026-12-15"),
        Case(text: "Watch Dune for the 3rd time", title: "Watch Dune for the 3rd time", due: "none"),
        Case(text: "Hockey every other week", title: "Hockey", due: "2026-12-10", repeats: "Every 2 weeks"),
        Case(text: "Read 20 pages", title: "Read 20 pages", due: "none"),
        Case(text: "todo: buy milk", title: "Buy milk", due: "none"),
        Case(text: "Pay council tax 1st march !high", title: "Pay council tax", due: "2027-03-01", priority: .high),
        Case(text: "Coffee with Jo tmrw 10am #work", title: "Coffee with Jo", due: "2026-12-11 10:00", list: "Work"),
    ]

    @_optimize(none)
    static func text(now: Date) -> (text: String, failed: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        calendar.locale = Locale(identifier: "en_GB")

        let day = DateFormatter()
        day.calendar = calendar
        day.timeZone = calendar.timeZone
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        let minute = DateFormatter()
        minute.calendar = calendar
        minute.timeZone = calendar.timeZone
        minute.locale = Locale(identifier: "en_US_POSIX")
        minute.dateFormat = "yyyy-MM-dd HH:mm"

        var out = "To-Do parser, now \(minute.string(from: now)) UTC\n\n"
        var passed = 0
        var failed = 0

        for test in cases {
            let parse = TodoParser.parse(test.text, now: now, calendar: calendar)
            let due = parse.due.map { parse.hasTime ? minute.string(from: $0) : day.string(from: $0) } ?? "none"
            let list = parse.listName ?? "none"
            let repeats = parse.repeats?.label ?? "none"

            var problems: [String] = []
            if let want = test.title, want != parse.title { problems.append("title \"\(parse.title)\", wanted \"\(want)\"") }
            if let want = test.due, want != due { problems.append("due \(due), wanted \(want)") }
            if let want = test.priority, want != parse.priority { problems.append("priority \(parse.priority.label), wanted \(want.label)") }
            if let want = test.list, want != list { problems.append("list \(list), wanted \(want)") }
            if let want = test.repeats, want != repeats { problems.append("repeats \(repeats), wanted \(want)") }

            var got = "\(parse.title) · \(due)"
            if parse.priority != .none { got += " · \(parse.priority.label)" }
            if parse.listName != nil { got += " · #\(list)" }
            if parse.repeats != nil { got += " · \(repeats)" }

            if problems.isEmpty {
                passed += 1
                out += "PASS  \"\(test.text)\"  ->  \(got)\n"
            } else {
                failed += 1
                out += "FAIL  \"\(test.text)\"  ->  \(got)\n      " + problems.joined(separator: "; ") + "\n"
            }
        }

        // Ticking off a repeating to-do makes the next one.
        out += "\nRepeats\n"
        func check(_ name: String, _ got: Date, _ want: String, hasTime: Bool) {
            let text = hasTime ? minute.string(from: got) : day.string(from: got)
            if text == want {
                passed += 1
                out += "PASS  \(name)  ->  \(text)\n"
            } else {
                failed += 1
                out += "FAIL  \(name)  ->  \(text), wanted \(want)\n"
            }
        }
        func at(_ text: String) -> Date {
            (text.count > 10 ? minute.date(from: text) : day.date(from: text)) ?? now
        }
        check("rent, monthly, due 1 Dec",
              TodoStore.nextDue(after: at("2026-12-01"), rule: TodoRepeat(unit: .month), hasTime: false, now: now, calendar: calendar),
              "2027-01-01", hasTime: false)
        check("gym, weekdays, due Fri 7am",
              TodoStore.nextDue(after: at("2026-12-11 07:00"), rule: TodoRepeat(unit: .weekday), hasTime: true, now: now, calendar: calendar),
              "2026-12-14 07:00", hasTime: true)
        check("plants, every 2 days, last due 3 Dec (catches up)",
              TodoStore.nextDue(after: at("2026-12-03"), rule: TodoRepeat(unit: .day, every: 2), hasTime: false, now: now, calendar: calendar),
              "2026-12-11", hasTime: false)
        check("tennis, weekly, due Sat 10am",
              TodoStore.nextDue(after: at("2026-12-12 10:00"), rule: TodoRepeat(unit: .week), hasTime: true, now: now, calendar: calendar),
              "2026-12-19 10:00", hasTime: true)

        // Saving and opening again.
        out += "\nSaving\n"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("elevate-todo-report-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = TodoStore(file: file)
        let added = store.add(TodoParser.parse("Dentist 20 Dec 3:30pm #Health !!", now: now, calendar: calendar))
        _ = store.add(TodoParser.parse("Buy sun cream", now: now, calendar: calendar))
        _ = store.add(TodoParser.parse("Gym every weekday at 7am", now: now, calendar: calendar))
        store.saveNow()
        let reopened = TodoStore(file: file)
        let same = reopened.items.first { $0.id == added.id }
        let saveProblems = [
            reopened.items.count == 3 ? nil : "\(reopened.items.count) to-dos, wanted 3",
            reopened.lists.map(\.name) == ["Health"] ? nil : "lists \(reopened.lists.map(\.name)), wanted [Health]",
            same?.title == "Dentist" ? nil : "title \(same?.title ?? "missing")",
            same?.due == added.due ? nil : "due changed",
            same?.priority == .medium ? nil : "priority changed",
            same?.listID == added.listID && added.listID != nil ? nil : "list changed",
            reopened.items.contains { $0.repeats == TodoRepeat(unit: .weekday) } ? nil : "repeat lost",
            reopened.loadProblem == nil ? nil : "load problem: \(reopened.loadProblem ?? "")",
        ].compactMap { $0 }
        if saveProblems.isEmpty {
            passed += 1
            out += "PASS  3 to-dos and a list saved and opened again\n"
        } else {
            failed += 1
            out += "FAIL  saving: " + saveProblems.joined(separator: "; ") + "\n"
        }

        // A damaged file is moved aside, not lost.
        let broken = FileManager.default.temporaryDirectory.appendingPathComponent("elevate-todo-broken-\(UUID().uuidString).json")
        try? Data("{ not json".utf8).write(to: broken)
        let damaged = TodoStore(file: broken)
        let movedAside = (try? FileManager.default.contentsOfDirectory(atPath: broken.deletingLastPathComponent().path))?
            .contains { $0.hasPrefix("Todos-unreadable-") } ?? false
        if damaged.items.isEmpty, damaged.loadProblem != nil {
            passed += 1
            out += "PASS  a damaged file opens empty with a warning (moved aside: \(movedAside))\n"
        } else {
            failed += 1
            out += "FAIL  a damaged file: \(damaged.items.count) to-dos, problem \(damaged.loadProblem ?? "none")\n"
        }
        try? FileManager.default.removeItem(at: broken)
        let temp = broken.deletingLastPathComponent()
        for name in (try? FileManager.default.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix("Todos-unreadable-") {
            try? FileManager.default.removeItem(at: temp.appendingPathComponent(name))
        }

        out += "\n\(passed) passed, \(failed) failed\n"
        return (out, failed)
    }
}
