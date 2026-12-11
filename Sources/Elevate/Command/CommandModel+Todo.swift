import SwiftUI

/// To-dos in Elevate Command: open the list, find a to-do, or add one
/// ("todo buy milk", or anything with a day or time in it).
extension CommandModel {
    private static let todoPrefixes = ["todo ", "to-do ", "to do ", "add ", "task ", "remind me to ", "remember to "]

    func todoActionItem() -> CommandItem {
        let store = TodoStore.shared
        let today = store.count(.today)
        let late = store.items(in: .today).filter { $0.isOverdue() }.count
        var subtitle = today == 0 ? "Nothing due today" : today == 1 ? "1 to do today" : "\(today) to do today"
        if late > 0 { subtitle += " · \(late) late" }
        return CommandItem(
            id: "action.todo",
            title: "To-Do List",
            subtitle: subtitle,
            icon: .symbol("checklist", Color(red: 1.0, green: 0.7, blue: 0.15)),
            kind: .action,
            keywords: ["todo", "to do", "to-do", "tasks", "list", "reminders", "today", "plan"],
            customVerb: "Open"
        ) {
            TodoController.shared.show(section: .today)
        }
    }

    /// Open to-dos, so typing part of one finds it.
    func todoSearchItems() -> [CommandItem] {
        let store = TodoStore.shared
        return store.items.filter { !$0.isDone }.map { item in
            var parts: [String] = []
            if let due = item.due { parts.append(TodoDates.label(due, hasTime: item.hasTime)) }
            if let list = store.list(item.listID) { parts.append("#" + list.name) }
            if item.priority != .none { parts.append(item.priority.marks) }
            let late = item.isOverdue()
            return CommandItem(
                id: "todo." + item.id.uuidString,
                title: item.title,
                subtitle: (late ? "Late · " : "") + (parts.isEmpty ? "Anytime" : parts.joined(separator: " · ")),
                icon: .symbol(late ? "exclamationmark.circle.fill" : "circle", late ? TodoPalette.late : Color(red: 1.0, green: 0.7, blue: 0.15)),
                kind: .todo,
                keywords: item.notes.isEmpty ? [] : [item.notes]
            ) {
                TodoController.shared.show(item: item.id)
            }
        }
    }

    /// "Add To-Do" for what's typed. `first` when it's clearly meant as one.
    func todoAddItem(_ text: String) -> (item: CommandItem, first: Bool)? {
        let lower = text.lowercased()
        var body = text
        var asked = false
        for prefix in Self.todoPrefixes where lower.hasPrefix(prefix) {
            body = String(text.dropFirst(prefix.count))
            asked = true
            break
        }
        let trimmed = body.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var parse = TodoParser.parse(trimmed)
        let hasWhen = parse.due != nil || parse.repeats != nil
        guard asked || (parse.understoodSomething && hasWhen) else { return nil }
        // Nothing said about when: today, so it's there next time you look.
        if parse.due == nil { parse.due = Calendar.current.startOfDay(for: Date()) }

        var parts: [String] = []
        if let due = parse.due { parts.append(TodoDates.label(due, hasTime: parse.hasTime)) }
        if let rule = parse.repeats { parts.append(rule.label) }
        if parse.priority != .none { parts.append(parse.priority.label + " priority") }
        if let list = parse.listName { parts.append("#" + list) }

        let notch = self.notch
        let todo = parse
        let item = CommandItem(
            id: "todo.add",
            title: "Add To-Do: “\(parse.title)”",
            subtitle: parts.joined(separator: " · "),
            icon: .symbol("plus.circle.fill", Color(red: 1.0, green: 0.7, blue: 0.15)),
            kind: .todo,
            customVerb: "Add"
        ) {
            let added = TodoStore.shared.add(todo)
            Haptics.tap()
            notch.confirm(todo: added)
        }
        return (item, asked || !Self.looksLikeQuestion(text))
    }
}
