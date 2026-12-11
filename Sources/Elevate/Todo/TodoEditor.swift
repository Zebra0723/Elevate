import AppKit
import SwiftUI

/// Opens under a to-do: notes, when, time, priority, list, repeat, steps.
/// Built from small separate pieces: one deeply nested view body made the
/// compiler take forever.
struct TodoEditor: View {
    let id: UUID
    @ObservedObject var model: TodoViewModel
    @ObservedObject var store: TodoStore

    @State private var newStep = ""

    private var item: TodoItem? { store.items.first { $0.id == id } }

    var body: some View {
        if let item {
            editor(item)
        }
    }

    private func editor(_ item: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            notesField(item)
            EditorRow(label: "When", content: whenControls(item))
            EditorRow(label: "Time", content: timeControls(item))
            EditorRow(label: "Priority", content: priorityPicker(item))
            listAndRepeat(item)
            stepList(item)
            stepAdder
            actions(item)
        }
        .padding(.leading, 45)
        .padding(.trailing, 14)
        .padding(.bottom, 14)
    }

    // MARK: Pieces

    private func notesField(_ item: TodoItem) -> some View {
        TextField("Notes", text: binding(\.notes, item), axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Color.white.opacity(0.75))
            .lineLimit(1...5)
    }

    private func whenControls(_ item: TodoItem) -> some View {
        let isToday = isDay(item, 0)
        let isTomorrow = isDay(item, 1)
        let hasDate = item.due != nil
        return HStack(spacing: 5) {
            DayChoice(title: "Today", selected: isToday, action: today)
            DayChoice(title: "Tomorrow", selected: isTomorrow, action: tomorrow)
            DayChoice(title: "Next Week", selected: false, action: nextWeek)
            DayChoice(title: "No Date", selected: !hasDate, action: noDate)
            if hasDate {
                datePicker
            }
        }
    }

    private var datePicker: some View {
        DatePicker("", selection: dayBinding, displayedComponents: .date)
            .datePickerStyle(.field)
            .labelsHidden()
            .fixedSize()
    }

    private func timeControls(_ item: TodoItem) -> some View {
        let hasTime = item.hasTime
        return HStack(spacing: 8) {
            timeSwitch
            if hasTime {
                timePicker
                Text("Elevate reminds you in the notch")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
        }
    }

    private var timeSwitch: some View {
        Toggle("", isOn: hasTimeBinding)
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
    }

    private var timePicker: some View {
        DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute)
            .datePickerStyle(.field)
            .labelsHidden()
            .fixedSize()
    }

    private func priorityPicker(_ item: TodoItem) -> some View {
        Picker("", selection: binding(\.priority, item)) {
            ForEach(TodoPriority.allCases) { priority in
                Text(priority == TodoPriority.none ? "None" : priority.marks).tag(priority)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 210)
    }

    private func listAndRepeat(_ item: TodoItem) -> some View {
        let lists = listPicker(item)
        let repeats = repeatPicker(item)
        return HStack(spacing: 18) {
            EditorRow(label: "List", content: lists)
            EditorRow(label: "Repeat", width: 50, content: repeats)
        }
    }

    private func listPicker(_ item: TodoItem) -> some View {
        let lists = store.lists
        return Picker("", selection: binding(\.listID, item)) {
            Text("None").tag(UUID?.none)
            ForEach(lists) { list in
                Text(list.name).tag(UUID?.some(list.id))
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func repeatPicker(_ item: TodoItem) -> some View {
        let choices = repeatChoices(item)
        return Picker("", selection: binding(\.repeats, item)) {
            Text("Never").tag(TodoRepeat?.none)
            ForEach(choices, id: \.self) { rule in
                Text(rule.label).tag(TodoRepeat?.some(rule))
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func stepList(_ item: TodoItem) -> some View {
        let steps = item.subtasks
        let id = self.id
        let store = self.store
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(steps) { step in
                StepRow(
                    step: step,
                    toggle: { store.toggleSubtask(step.id, in: id) },
                    remove: { Self.removeStep(step.id, from: id, in: store) }
                )
            }
        }
    }

    private var stepAdder: some View {
        HStack(spacing: 9) {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.4))
                .frame(width: 13)
            TextField("Add a step", text: $newStep)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit(addStep)
        }
    }

    private func actions(_ item: TodoItem) -> some View {
        let model = self.model
        let id = self.id
        return HStack {
            Button(action: { model.delete(item) }) {
                Label("Delete", systemImage: "trash")
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(TodoPalette.late.opacity(0.9))
            Spacer()
            Button("Done", action: { model.toggleExpanded(id) })
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(model.accent)
        }
    }

    // MARK: Changes

    private func today() { setDay(0) }
    private func tomorrow() { setDay(1) }
    private func nextWeek() { setDay(7) }
    private func noDate() { store.move(id, toDay: nil) }

    private func addStep() {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, var changed = item else { return }
        changed.subtasks.append(TodoSubtask(title: title))
        store.update(changed)
        newStep = ""
    }

    private static func removeStep(_ step: UUID, from id: UUID, in store: TodoStore) {
        guard var changed = store.items.first(where: { $0.id == id }) else { return }
        changed.subtasks.removeAll { $0.id == step }
        store.update(changed)
    }

    private func isDay(_ item: TodoItem, _ offset: Int) -> Bool {
        guard let due = item.due else { return false }
        let calendar = Calendar.current
        guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: model.now)) else { return false }
        return calendar.isDate(due, inSameDayAs: day)
    }

    private func setDay(_ offset: Int) {
        let calendar = Calendar.current
        store.move(id, toDay: calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: model.now)))
    }

    private func repeatChoices(_ item: TodoItem) -> [TodoRepeat] {
        var choices = TodoRepeat.presets
        if let current = item.repeats, !choices.contains(current) { choices.append(current) }
        return choices
    }

    // MARK: Bindings

    /// Reads the saved to-do (or the last one seen, while it's going away).
    private func binding<T>(_ key: WritableKeyPath<TodoItem, T>, _ fallback: TodoItem) -> Binding<T> {
        let id = self.id
        let store = self.store
        return Binding(
            get: { (store.items.first(where: { $0.id == id }) ?? fallback)[keyPath: key] },
            set: { value in
                guard var changed = store.items.first(where: { $0.id == id }) else { return }
                changed[keyPath: key] = value
                store.update(changed)
            }
        )
    }

    private var dayBinding: Binding<Date> {
        let id = self.id
        let store = self.store
        let now = model.now
        return Binding(
            get: { store.items.first(where: { $0.id == id })?.due ?? now },
            set: { day in store.move(id, toDay: day) }
        )
    }

    private var timeBinding: Binding<Date> {
        let id = self.id
        let store = self.store
        let now = model.now
        return Binding(
            get: { store.items.first(where: { $0.id == id })?.due ?? now },
            set: { time in Self.setTime(time, of: id, in: store, now: now) }
        )
    }

    private var hasTimeBinding: Binding<Bool> {
        let id = self.id
        let store = self.store
        let now = model.now
        return Binding(
            get: { store.items.first(where: { $0.id == id })?.hasTime ?? false },
            set: { on in Self.setHasTime(on, of: id, in: store, now: now) }
        )
    }

    private static func setTime(_ time: Date, of id: UUID, in store: TodoStore, now: Date) {
        guard var changed = store.items.first(where: { $0.id == id }) else { return }
        let calendar = Calendar.current
        let day = changed.due ?? calendar.startOfDay(for: now)
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        changed.due = calendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: day)
        changed.hasTime = true
        store.update(changed)
    }

    private static func setHasTime(_ on: Bool, of id: UUID, in store: TodoStore, now: Date) {
        guard var changed = store.items.first(where: { $0.id == id }) else { return }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: changed.due ?? now)
        if on {
            // The next whole hour today, or 9 am on another day.
            let hour = calendar.isDate(day, inSameDayAs: now)
                ? min(calendar.component(.hour, from: now) + 1, 23)
                : 9
            changed.due = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
            changed.hasTime = true
        } else {
            changed.due = day
            changed.hasTime = false
        }
        store.update(changed)
    }
}

/// "When   [Today] [Tomorrow]…": a label and its controls.
private struct EditorRow<Content: View>: View {
    let label: String
    var width: CGFloat = 64
    let content: Content

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.4))
                .frame(width: width, alignment: .leading)
            content
        }
    }
}

/// One step: a box to tick, its name, and × to remove it.
private struct StepRow: View {
    let step: TodoSubtask
    let toggle: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Button(action: toggle) {
                Image(systemName: step.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13))
                    .foregroundStyle(step.done ? TodoPalette.done : Color.white.opacity(0.45))
            }
            .buttonStyle(.plain)
            Text(step.title)
                .font(.system(size: 13))
                .strikethrough(step.done, color: Color.white.opacity(0.4))
                .foregroundStyle(Color.white.opacity(step.done ? 0.4 : 0.85))
            Spacer(minLength: 0)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.3))
            }
            .buttonStyle(.plain)
            .help("Remove step")
        }
    }
}

private struct DayChoice: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(selected ? 0.95 : 0.6))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(selected ? 0.18 : 0.07)))
        }
        .buttonStyle(.plain)
    }
}
