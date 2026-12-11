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

    private var currentList: TodoList? {
        if case .list(let id) = model.section { return store.list(id) }
        return nil
    }

    private var listsMenu: some View {
        let current = currentList
        return Menu {
            listsMenuItems(current)
        } label: {
            ListsMenuLabel(name: current?.name, colour: current.map { TodoPalette.list($0.colour) })
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder
    private func listsMenuItems(_ current: TodoList?) -> some View {
        if store.lists.isEmpty {
            Text("Type #name in a to-do to start a list")
        }
        ForEach(listChoices) { choice in
            Button(choice.title) { model.select(.list(choice.id)) }
        }
        if let current {
            Divider()
            Button("Delete “\(current.name)” List", role: .destructive) { deleteList(current.id) }
        }
    }

    private struct ListChoice: Identifiable {
        let id: UUID
        let title: String
    }

    private var listChoices: [ListChoice] {
        store.lists.map { ListChoice(id: $0.id, title: "\($0.name)  (\(model.count(.list($0.id))))") }
    }

    private func deleteList(_ id: UUID) {
        store.deleteList(id)
        model.select(.today)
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

/// The Lists button: the list being shown, or "Lists".
private struct ListsMenuLabel: View {
    let name: String?
    let colour: Color?

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(colour ?? Color.white.opacity(0.4))
                .frame(width: 7, height: 7)
            Text(name ?? "Lists")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(name == nil ? 0.6 : 0.95))
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.4))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(name == nil ? 0.05 : 0.13)))
    }
}
