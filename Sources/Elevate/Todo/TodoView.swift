import AppKit
import SwiftUI

/// The To-Do panel: a greeting, a field to add things in plain English,
/// and today's to-dos to tick off.
struct TodoView: View {
    @ObservedObject var model: TodoViewModel
    @ObservedObject var store: TodoStore
    /// See-through glass in the app; solid for snapshots.
    var glass = true

    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            addField
            chipRow
            tabs
            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
            content
            footer
        }
        .frame(width: TodoLayout.width)
        .frame(maxHeight: .infinity)
        .background(background)
        .overlay(alignment: .bottom) { toast }
        .clipShape(RoundedRectangle(cornerRadius: TodoLayout.corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TodoLayout.corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { addFocused = true }
        .onChange(of: model.focusToken) { _, _ in addFocused = true }
    }

    // MARK: - Header

    private var header: some View {
        let done = store.doneToday(now: model.now)
        let open = model.count(.today)
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.greeting)
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text(TodoDates.long(model.now) + "  ·  " + model.summary)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 10)
            if done + open > 0 {
                TodoRing(done: done, total: done + open)
            }
            Button {
                model.onClose?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Close (esc)")
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    // MARK: - Adding

    private var addField: some View {
        HStack(spacing: 11) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(model.accent)
            TextField(
                "",
                text: $model.draft,
                prompt: Text("Add a to-do… try “call mum tomorrow 5pm”")
                    .foregroundColor(Color.white.opacity(0.3))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 16))
            .foregroundStyle(Color.white)
            .focused($addFocused)
            .onSubmit { model.submit() }
            if !model.draft.isEmpty {
                KeyHint(keys: "↩", label: "Add")
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(addFocused ? 0.1 : 0.07))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(model.accent.opacity(addFocused ? 0.5 : 0), lineWidth: 1.2)
        }
        .padding(.horizontal, 20)
        .animation(.easeOut(duration: 0.15), value: model.draft.isEmpty)
    }

    /// What's been understood so far, or a tip.
    private var chipRow: some View {
        let chips = model.draftChips
        return HStack(spacing: 6) {
            if chips.isEmpty {
                Text("Add a day or time, !priority, #list, or “every week”")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.white.opacity(0.28))
            } else {
                ForEach(chips) { chip in
                    ChipView(chip: chip)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
        .frame(height: 34)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: chips)
    }

    // MARK: - Pages

    private var tabs: some View {
        HStack(spacing: 4) {
            TabPill(title: "Today", symbol: "star.fill", tint: TodoPalette.today, count: model.count(.today),
                    selected: model.section == .today) { model.select(.today) }
            TabPill(title: "Upcoming", symbol: "calendar", tint: TodoPalette.upcoming, count: model.count(.upcoming),
                    selected: model.section == .upcoming) { model.select(.upcoming) }
            TabPill(title: "Anytime", symbol: "tray.fill", tint: TodoPalette.anytime, count: model.count(.anytime),
                    selected: model.section == .anytime) { model.select(.anytime) }
            TabPill(title: "Done", symbol: "checkmark.circle.fill", tint: TodoPalette.done, count: nil,
                    selected: model.section == .done) { model.select(.done) }
            Spacer(minLength: 0)
            listsMenu
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var listsMenu: some View {
        let current: TodoList? = {
            if case .list(let id) = model.section { return store.list(id) }
            return nil
        }()
        return Menu {
            if store.lists.isEmpty {
                Text("Type #name in a to-do to start a list")
            }
            ForEach(store.lists) { list in
                Button {
                    model.select(.list(list.id))
                } label: {
                    Text("\(list.name)  (\(model.count(.list(list.id))))")
                }
            }
            if let current {
                Divider()
                Button("Delete “\(current.name)” List", role: .destructive) {
                    store.deleteList(current.id)
                    model.select(.today)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(current.map { TodoPalette.list($0.colour) } ?? Color.white.opacity(0.4))
                    .frame(width: 7, height: 7)
                Text(current?.name ?? "Lists")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(current == nil ? 0.6 : 0.95))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.4))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(current == nil ? 0.05 : 0.13)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - To-dos

    @ViewBuilder
    private var content: some View {
        let groups = model.groups()
        if groups.isEmpty {
            emptyState
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(groups) { group in
                        if let title = group.title {
                            GroupHeader(
                                title: title,
                                tint: group.tint,
                                count: group.items.count,
                                showsClear: model.section == .done && group.id == groups.first?.id,
                                onClear: { withAnimation { store.clearDone() } }
                            )
                        }
                        ForEach(group.items) { item in
                            TodoRowView(
                                item: item,
                                model: model,
                                store: store,
                                expanded: model.expanded == item.id,
                                highlighted: model.highlighted == item.id
                            )
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .move(edge: .top)),
                                removal: .opacity.combined(with: .scale(scale: 0.96))
                            ))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 56)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var emptyState: some View {
        let (symbol, title, detail): (String, String, String) = {
            switch model.section {
            case .today:
                return store.doneToday(now: model.now) > 0
                    ? ("checkmark.seal.fill", "All done for today", "Nice work. Anything else? Type it above.")
                    : ("sun.max.fill", "Nothing on today", "Type something above, like “gym tomorrow 7am”.")
            case .upcoming:
                return ("calendar", "Nothing planned yet", "Add a day to a to-do, like “dentist friday 3pm”.")
            case .anytime:
                return ("tray.fill", "No someday to-dos", "To-dos without a day land here.")
            case .done:
                return ("checkmark.circle.fill", "Nothing ticked off yet", "Finished to-dos show up here.")
            case .list:
                return ("number", "This list is empty", "Add #\(model.title) to a to-do to put it here.")
            }
        }()
        return VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(LinearGradient(
                    colors: [model.accent, model.accent.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .shadow(color: model.accent.opacity(0.35), radius: 14)
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.88))
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.45))
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, 40)
    }

    // MARK: - Footer, toast, background

    private var footer: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(model.accent)
                Text("Elevate To-Do")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            KeyHint(keys: "↩", label: "Add")
            KeyHint(keys: "⌘1–4", label: "Pages")
            KeyHint(keys: "esc", label: "Close")
        }
        .padding(.horizontal, 18)
        .frame(height: 34)
        .background(Color.white.opacity(0.045))
    }

    @ViewBuilder
    private var toast: some View {
        if let toast = model.toast {
            HStack(spacing: 10) {
                Image(systemName: toast.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(toast.tint)
                Text(toast.text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .lineLimit(1)
                Button("Undo") { model.undoToast() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(model.accent)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color(white: 0.17)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.4), radius: 14, y: 6)
            .padding(.bottom, 48)
            .padding(.horizontal, 30)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .id(toast.id)
        }
    }

    @ViewBuilder
    private var background: some View {
        ZStack {
            if glass {
                VisualEffectBackground()
                Color.black.opacity(0.42)
            } else {
                Color(red: 0.09, green: 0.09, blue: 0.11)
            }
            // A soft glow in the page's colour.
            RadialGradient(
                colors: [model.accent.opacity(0.2), Color.clear],
                center: UnitPoint(x: 0.12, y: 0.0),
                startRadius: 10,
                endRadius: 380
            )
            .animation(.easeInOut(duration: 0.4), value: model.section)
        }
    }
}

// MARK: - Rows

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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: tick) {
                    TodoCheck(done: done, tint: checkTint)
                }
                .buttonStyle(.plain)
                .help(item.isDone ? "Not done" : "Done")
                VStack(alignment: .leading, spacing: 3) {
                    if expanded {
                        TextField("Title", text: titleBinding, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1...3)
                            .onSubmit { model.toggleExpanded(item.id) }
                    } else {
                        Text(item.title)
                            .font(.system(size: 14.5, weight: .medium))
                            .strikethrough(done, color: Color.white.opacity(0.5))
                            .foregroundStyle(Color.white.opacity(done ? 0.4 : 0.95))
                            .lineLimit(2)
                    }
                    meta
                }
                .padding(.top, 1)
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture { model.toggleExpanded(item.id) }

            if expanded {
                TodoEditor(id: item.id, model: model, store: store)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(expanded ? 0.075 : hovering ? 0.045 : 0))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(model.accent.opacity(highlighted ? 0.7 : 0), lineWidth: 1.5)
        }
        .onHover { hovering = $0 }
        .contextMenu { menu }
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
    @ViewBuilder
    private var meta: some View {
        let list = store.list(item.listID)
        let showList: Bool = {
            if case .list = model.section { return false }
            return list != nil
        }()
        let dueText = dueLabel
        if dueText != nil || item.repeats != nil || showList || !item.subtasks.isEmpty || !item.notes.isEmpty {
            HStack(spacing: 10) {
                if let dueText {
                    Label(dueText, systemImage: item.hasTime ? "clock" : "calendar")
                        .foregroundStyle(late ? TodoPalette.late : Color.white.opacity(0.5))
                }
                if let rule = item.repeats {
                    Label(rule.label, systemImage: "repeat")
                        .labelStyle(.iconOnly)
                        .help(rule.label)
                }
                if showList, let list {
                    HStack(spacing: 4) {
                        Circle().fill(TodoPalette.list(list.colour)).frame(width: 6, height: 6)
                        Text(list.name)
                    }
                }
                if !item.subtasks.isEmpty {
                    Label("\(item.doneSubtasks)/\(item.subtasks.count)", systemImage: "checklist")
                }
                if !item.notes.isEmpty {
                    Image(systemName: "note.text")
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.45))
            .labelStyle(TightLabel())
            .lineLimit(1)
        }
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
            HStack(spacing: 4) {
                if model.section != .today {
                    RowButton(symbol: "star.fill", help: "Do today") { move(0) }
                }
                RowButton(symbol: "arrow.turn.up.right", help: "Move to tomorrow") { move(1) }
                RowButton(symbol: "trash", help: "Delete") { model.delete(item) }
            }
            .transition(.opacity)
        } else if item.priority != .none && !done {
            Text(item.priority.marks)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(item.priority.colour)
                .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button(item.isDone ? "Mark as Not Done" : "Mark as Done") { model.toggle(item) }
        Divider()
        Button("Today") { move(0) }
        Button("Tomorrow") { move(1) }
        Button("Next Week") { move(7) }
        Button("No Date") { withAnimation { store.move(item.id, toDay: nil) } }
        Divider()
        Menu("Priority") {
            ForEach(TodoPriority.allCases) { priority in
                Button(priority == .none ? "None" : "\(priority.marks)  \(priority.label)") {
                    var changed = item
                    changed.priority = priority
                    store.update(changed)
                }
            }
        }
        Menu("List") {
            Button("No List") {
                var changed = item
                changed.listID = nil
                store.update(changed)
            }
            ForEach(store.lists) { list in
                Button(list.name) {
                    var changed = item
                    changed.listID = list.id
                    store.update(changed)
                }
            }
        }
        Divider()
        Button("Delete", role: .destructive) { model.delete(item) }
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

/// How much of today is done.
struct TodoRing: View {
    let done: Int
    let total: Int

    private var progress: CGFloat { total == 0 ? 0 : CGFloat(done) / CGFloat(total) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.1), lineWidth: 5)
            Circle()
                .trim(from: 0, to: max(progress, 0.001))
                .stroke(
                    AngularGradient(
                        colors: [TodoPalette.today, Color(red: 1.0, green: 0.55, blue: 0.3), TodoPalette.done, TodoPalette.today],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: progress)
            if done == total {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(TodoPalette.done)
            } else {
                VStack(spacing: -1) {
                    Text("\(done)/\(total)")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white)
                    Text("done")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
        }
        .frame(width: 50, height: 50)
        .help("\(done) of \(total) done today")
    }
}

private struct TabPill: View {
    let title: String
    let symbol: String
    let tint: Color
    let count: Int?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(selected ? tint : Color.white.opacity(0.45))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(selected ? 0.95 : 0.6))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(selected ? Color.black.opacity(0.75) : Color.white.opacity(0.55))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(selected ? tint : Color.white.opacity(0.1)))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(selected ? 0.13 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct GroupHeader: View {
    let title: String
    let tint: Color
    let count: Int
    let showsClear: Bool
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(tint)
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.3))
            Spacer(minLength: 0)
            if showsClear {
                Button("Clear All", action: onClear)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}

private struct ChipView: View {
    let chip: TodoChip

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: chip.symbol)
                .font(.system(size: 9.5, weight: .bold))
            Text(chip.text)
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(chip.implied ? Color.white.opacity(0.45) : chip.tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(chip.implied ? Color.white.opacity(0.06) : chip.tint.opacity(0.16)))
        .overlay(Capsule().strokeBorder(chip.implied ? Color.white.opacity(0.08) : chip.tint.opacity(0.3), lineWidth: 1))
        .transition(.scale(scale: 0.8).combined(with: .opacity))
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

// MARK: - Editing

/// Opens under a to-do: title, notes, when, priority, list, repeat, steps.
struct TodoEditor: View {
    let id: UUID
    @ObservedObject var model: TodoViewModel
    @ObservedObject var store: TodoStore

    @State private var newStep = ""

    private var item: TodoItem? { store.items.first { $0.id == id } }

    var body: some View {
        if let item {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Notes", text: binding(\.notes, item), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .lineLimit(1...5)

                field("When") {
                    HStack(spacing: 5) {
                        DayChoice(title: "Today", selected: isDay(item, 0)) { setDay(0) }
                        DayChoice(title: "Tomorrow", selected: isDay(item, 1)) { setDay(1) }
                        DayChoice(title: "Next Week", selected: false) { setDay(7) }
                        DayChoice(title: "No Date", selected: item.due == nil) { store.move(id, toDay: nil) }
                        if item.due != nil {
                            DatePicker("", selection: dayBinding, displayedComponents: .date)
                                .datePickerStyle(.field)
                                .labelsHidden()
                                .fixedSize()
                        }
                    }
                }

                field("Time") {
                    HStack(spacing: 8) {
                        Toggle("", isOn: hasTimeBinding)
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .labelsHidden()
                        if item.hasTime {
                            DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute)
                                .datePickerStyle(.field)
                                .labelsHidden()
                                .fixedSize()
                            Text("Elevate reminds you in the notch")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.35))
                        }
                    }
                }

                field("Priority") {
                    Picker("", selection: binding(\.priority, item)) {
                        ForEach(TodoPriority.allCases) { priority in
                            Text(priority == .none ? "None" : priority.marks).tag(priority)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }

                HStack(spacing: 18) {
                    field("List") {
                        Picker("", selection: binding(\.listID, item)) {
                            Text("None").tag(UUID?.none)
                            ForEach(store.lists) { list in
                                Text(list.name).tag(UUID?.some(list.id))
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    field("Repeat", width: 50) {
                        Picker("", selection: binding(\.repeats, item)) {
                            Text("Never").tag(TodoRepeat?.none)
                            ForEach(repeatChoices(item), id: \.self) { rule in
                                Text(rule.label).tag(TodoRepeat?.some(rule))
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }

                steps(item)

                HStack {
                    Button {
                        model.delete(item)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TodoPalette.late.opacity(0.9))
                    Spacer()
                    Button("Done") { model.toggleExpanded(id) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(model.accent)
                }
            }
            .padding(.leading, 45)
            .padding(.trailing, 14)
            .padding(.bottom, 14)
        }
    }

    private func field<Content: View>(_ label: String, width: CGFloat = 64, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.4))
                .frame(width: width, alignment: .leading)
            content()
        }
    }

    @ViewBuilder
    private func steps(_ item: TodoItem) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(item.subtasks) { step in
                HStack(spacing: 9) {
                    Button {
                        store.toggleSubtask(step.id, in: id)
                    } label: {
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
                    Button {
                        var changed = item
                        changed.subtasks.removeAll { $0.id == step.id }
                        store.update(changed)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.3))
                    }
                    .buttonStyle(.plain)
                    .help("Remove step")
                }
            }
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
    }

    private func addStep() {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, var changed = item else { return }
        changed.subtasks.append(TodoSubtask(title: title))
        store.update(changed)
        newStep = ""
    }

    // MARK: Bindings

    /// Reads the saved to-do (or the last one seen, while it's going away).
    private func binding<T>(_ key: WritableKeyPath<TodoItem, T>, _ fallback: TodoItem) -> Binding<T> {
        Binding(
            get: { (store.items.first(where: { $0.id == id }) ?? fallback)[keyPath: key] },
            set: { value in
                guard var changed = store.items.first(where: { $0.id == id }) else { return }
                changed[keyPath: key] = value
                store.update(changed)
            }
        )
    }

    private var dayBinding: Binding<Date> {
        Binding(
            get: { item?.due ?? model.now },
            set: { day in store.move(id, toDay: day) }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { item?.due ?? model.now },
            set: { time in
                guard var changed = item else { return }
                let calendar = Calendar.current
                let day = changed.due ?? calendar.startOfDay(for: model.now)
                let parts = calendar.dateComponents([.hour, .minute], from: time)
                changed.due = calendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: day)
                changed.hasTime = true
                store.update(changed)
            }
        )
    }

    private var hasTimeBinding: Binding<Bool> {
        Binding(
            get: { item?.hasTime ?? false },
            set: { on in
                guard var changed = item else { return }
                let calendar = Calendar.current
                let day = calendar.startOfDay(for: changed.due ?? model.now)
                if on {
                    // The next whole hour today, or 9 am on another day.
                    let hour = calendar.isDate(day, inSameDayAs: model.now)
                        ? min(calendar.component(.hour, from: model.now) + 1, 23)
                        : 9
                    changed.due = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
                    changed.hasTime = true
                } else {
                    changed.due = day
                    changed.hasTime = false
                }
                store.update(changed)
            }
        )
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
