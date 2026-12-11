import AppKit
import SwiftUI

/// One to-do: a circle to tick, the title, and when it's due.
struct TodoRowView: View {
    let item: TodoItem
    @ObservedObject var model: TodoViewModel
    let store: TodoStore
    let expanded: Bool
    let highlighted: Bool

    @State private var hovering = false
    @State private var ticking = false

    private var done: Bool { item.isDone || ticking }
    private var late: Bool { item.isOverdue(now: model.now) }

    // Built from small pieces: deeply nested view bodies make the
    // compiler take forever.
    var body: some View {
        let fill = Color.white.opacity(expanded ? 0.075 : hovering ? 0.045 : 0)
        let border = model.accent.opacity(highlighted ? 0.7 : 0)
        return VStack(alignment: .leading, spacing: 0) {
            mainRow
            if expanded {
                editor
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(border, lineWidth: 1.5))
        .onHover { hovering = $0 }
        .contextMenu { menu }
    }

    private var mainRow: some View {
        let id = item.id
        let model = self.model
        return HStack(alignment: .top, spacing: 12) {
            checkButton
            titleColumn
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { model.toggleExpanded(id) }
    }

    private var checkButton: some View {
        Button(action: tick) {
            TodoCheck(done: done, tint: checkTint)
        }
        .buttonStyle(.plain)
        .help(item.isDone ? "Not done" : "Done")
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 3) {
            if expanded {
                titleField
            } else {
                titleText
            }
            meta
        }
        .padding(.top, 1)
    }

    private var titleField: some View {
        let id = item.id
        let model = self.model
        return TextField("Title", text: titleBinding, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(Color.white)
            .lineLimit(1...3)
            .onSubmit { model.toggleExpanded(id) }
    }

    private var titleText: some View {
        Text(item.title)
            .font(.system(size: 14.5, weight: .medium))
            .strikethrough(done, color: Color.white.opacity(0.5))
            .foregroundStyle(Color.white.opacity(done ? 0.4 : 0.95))
            .lineLimit(2)
    }

    private var editor: some View {
        TodoEditor(id: item.id, model: model, store: store)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var titleBinding: Binding<String> {
        let id = item.id
        let fallback = item.title
        let store = self.store
        return Binding(
            get: { store.items.first(where: { $0.id == id })?.title ?? fallback },
            set: { title in
                guard var changed = store.items.first(where: { $0.id == id }) else { return }
                changed.title = title
                store.update(changed)
            }
        )
    }

    private var checkTint: Color {
        if item.isDone || ticking { return TodoPalette.done }
        return item.priority == .none ? Color.white.opacity(0.4) : item.priority.colour
    }

    /// When, how often, which list, steps, notes.
    private var meta: some View {
        var showList = true
        if case .list = model.section { showList = false }
        let list = showList ? store.list(item.listID) : nil
        return TodoMetaLine(
            due: dueLabel,
            hasTime: item.hasTime,
            late: late,
            repeats: item.repeats?.label,
            listName: list?.name,
            listColour: TodoPalette.list(list?.colour ?? 0),
            steps: item.subtasks.isEmpty ? nil : "\(item.doneSubtasks)/\(item.subtasks.count)",
            hasNotes: !item.notes.isEmpty
        )
    }

    /// Today's page only needs the time (or how late it is).
    private var dueLabel: String? {
        guard let due = item.due else { return nil }
        if item.isDone, let completed = item.completed {
            return "Done " + TodoDates.label(completed, hasTime: true, now: model.now)
        }
        if model.section == .today {
            if late {
                return item.hasTime && Calendar.current.isDate(due, inSameDayAs: model.now)
                    ? TodoDates.time(due)
                    : TodoDates.label(due, hasTime: item.hasTime, now: model.now)
            }
            return item.hasTime ? TodoDates.time(due) : nil
        }
        if model.section == .upcoming {
            return item.hasTime ? TodoDates.time(due) : nil
        }
        return TodoDates.label(due, hasTime: item.hasTime, now: model.now)
    }

    @ViewBuilder
    private var trailing: some View {
        if hovering && !item.isDone && !expanded {
            hoverButtons
                .transition(.opacity)
        } else if item.priority != .none && !done {
            Text(item.priority.marks)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(item.priority.colour)
                .padding(.top, 2)
        }
    }

    private var hoverButtons: some View {
        let showToday = model.section != .today
        return HStack(spacing: 4) {
            if showToday {
                RowButton(symbol: "star.fill", help: "Do today", action: doToday)
            }
            RowButton(symbol: "arrow.turn.up.right", help: "Move to tomorrow", action: doTomorrow)
            RowButton(symbol: "trash", help: "Delete", action: deleteItem)
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button(item.isDone ? "Mark as Not Done" : "Mark as Done", action: toggleDone)
        Divider()
        Button("Today", action: doToday)
        Button("Tomorrow", action: doTomorrow)
        Button("Next Week", action: doNextWeek)
        Button("No Date", action: clearDate)
        Divider()
        priorityMenu
        listMenu
        Divider()
        Button("Delete", role: .destructive, action: deleteItem)
    }

    private var priorityMenu: some View {
        let item = self.item
        let store = self.store
        return Menu("Priority") {
            ForEach(TodoPriority.allCases) { priority in
                Button(priority == TodoPriority.none ? "None" : "\(priority.marks)  \(priority.label)") {
                    Self.change(item.id, in: store) { $0.priority = priority }
                }
            }
        }
    }

    private var listMenu: some View {
        let item = self.item
        let store = self.store
        let lists = store.lists
        return Menu("List") {
            Button("No List") {
                Self.change(item.id, in: store) { $0.listID = nil }
            }
            ForEach(lists) { list in
                Button(list.name) {
                    Self.change(item.id, in: store) { $0.listID = list.id }
                }
            }
        }
    }

    private static func change(_ id: UUID, in store: TodoStore, _ edit: (inout TodoItem) -> Void) {
        guard var changed = store.items.first(where: { $0.id == id }) else { return }
        edit(&changed)
        store.update(changed)
    }

    private func toggleDone() { model.toggle(item) }
    private func doToday() { move(0) }
    private func doTomorrow() { move(1) }
    private func doNextWeek() { move(7) }
    private func deleteItem() { model.delete(item) }

    private func clearDate() {
        let id = item.id
        let store = self.store
        withAnimation { store.move(id, toDay: nil) }
    }

    private func move(_ days: Int) {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: model.now))
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            store.move(item.id, toDay: day)
        }
    }

    private func tick() {
        if item.isDone {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { model.toggle(item) }
            return
        }
        guard !ticking else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { ticking = true }
        Haptics.tap()
        let item = self.item
        let model = self.model
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { model.toggle(item) }
        }
    }
}

/// The round tick box: an outline, or filled green with a tick.
struct TodoCheck: View {
    let done: Bool
    let tint: Color

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(tint, lineWidth: done ? 0 : 1.8)
            Circle()
                .fill(tint)
                .scaleEffect(done ? 1 : 0.2)
                .opacity(done ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: 10.5, weight: .heavy))
                .foregroundStyle(Color.white)
                .scaleEffect(done ? 1 : 0.4)
                .opacity(done ? 1 : 0)
        }
        .frame(width: 21, height: 21)
        .contentShape(Circle().inset(by: -6))
    }
}

private struct RowButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(0.09)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// An icon and its text, close together.
private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// Under a to-do's title: when it's due, repeat, list, steps and notes.
private struct TodoMetaLine: View {
    let due: String?
    let hasTime: Bool
    let late: Bool
    let repeats: String?
    let listName: String?
    let listColour: Color
    let steps: String?
    let hasNotes: Bool

    private var isEmpty: Bool {
        due == nil && repeats == nil && listName == nil && steps == nil && !hasNotes
    }

    var body: some View {
        if !isEmpty {
            line
        }
    }

    private var line: some View {
        HStack(spacing: 10) {
            dueLabel
            repeatIcon
            listLabel
            stepsLabel
            notesIcon
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.45))
        .labelStyle(TightLabel())
        .lineLimit(1)
    }

    @ViewBuilder
    private var dueLabel: some View {
        if let due {
            Label(due, systemImage: hasTime ? "clock" : "calendar")
                .foregroundStyle(late ? TodoPalette.late : Color.white.opacity(0.5))
        }
    }

    @ViewBuilder
    private var repeatIcon: some View {
        if let repeats {
            Label(repeats, systemImage: "repeat")
                .labelStyle(.iconOnly)
                .help(repeats)
        }
    }

    @ViewBuilder
    private var listLabel: some View {
        if let listName {
            HStack(spacing: 4) {
                Circle().fill(listColour).frame(width: 6, height: 6)
                Text(listName)
            }
        }
    }

    @ViewBuilder
    private var stepsLabel: some View {
        if let steps {
            Label(steps, systemImage: "checklist")
        }
    }

    @ViewBuilder
    private var notesIcon: some View {
        if hasNotes {
            Image(systemName: "note.text")
        }
    }
}
