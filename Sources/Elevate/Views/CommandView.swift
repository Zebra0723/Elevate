import AppKit
import SwiftUI

/// Elevate Command: one search field for apps, Elevate's actions, your
/// orders, sums, and the web.
struct CommandView: View {
    @ObservedObject var model: CommandModel
    /// See-through glass in the app; a solid colour for snapshots, which
    /// can't draw what's behind a window.
    var glass = true

    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            field
            if !model.results.isEmpty {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                list
            }
            Spacer(minLength: 0)
            footer
        }
        .frame(width: CommandLayout.width, height: CommandLayout.height(rows: model.results.count), alignment: .top)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: CommandLayout.corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CommandLayout.corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { focused = true }
        .onChange(of: model.focusToken) { _, _ in focused = true }
    }

    // MARK: - Search field

    private var field: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.5))
            TextField(
                "",
                text: $model.query,
                prompt: Text("Search apps, orders, actions, or do maths…")
                    .foregroundColor(Color.white.opacity(0.32))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 21))
            .foregroundStyle(Color.white)
            .focused($focused)
            if !model.query.isEmpty {
                Button {
                    model.query = ""
                    model.focus()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: CommandLayout.fieldHeight)
    }

    // MARK: - Results

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.results.enumerated()), id: \.offset) { index, item in
                CommandRow(
                    item: item,
                    selected: index == model.selection,
                    appIcon: appIcon(for: item)
                )
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard case .active = phase else { return }
                    let pointer = NSEvent.mouseLocation
                    guard pointer != model.lastPointer else { return }
                    model.lastPointer = pointer
                    if model.selection != index { model.selection = index }
                }
                .onTapGesture {
                    model.selection = index
                    model.run(item)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, CommandLayout.listPadding)
    }

    private func appIcon(for item: CommandItem) -> NSImage? {
        if case .app(let url) = item.icon { return model.icon(for: url) }
        return nil
    }

    // MARK: - Footer

    private var footer: some View {
        let selected = model.results.indices.contains(model.selection) ? model.results[model.selection] : nil
        return HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "capsule.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AppSettings.defaultAccent)
                Text("Elevate Command")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            if let selected {
                KeyHint(keys: "↩", label: selected.verb)
            }
            KeyHint(keys: "↑↓", label: "Move")
            KeyHint(keys: "esc", label: "Close")
        }
        .padding(.horizontal, 16)
        .frame(height: CommandLayout.footerHeight)
        .background(Color.white.opacity(0.045))
    }

    @ViewBuilder
    private var background: some View {
        if glass {
            ZStack {
                VisualEffectBackground()
                Color.black.opacity(0.38)
            }
        } else {
            Color(red: 0.1, green: 0.1, blue: 0.12)
        }
    }
}

/// One result: icon, title, where it's from, and what Return does.
struct CommandRow: View {
    let item: CommandItem
    let selected: Bool
    let appIcon: NSImage?

    var body: some View {
        HStack(spacing: 12) {
            icon
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: item.kind == .calculator ? 17 : 14, weight: item.kind == .calculator ? .semibold : .medium))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 10)
            Text(selected ? item.verb : item.kind.rawValue)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(selected ? 0.75 : 0.35))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: CommandLayout.rowHeight)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(selected ? 0.13 : 0))
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch item.icon {
        case .app:
            if let appIcon {
                Image(nsImage: appIcon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.1))
            }
        case .symbol(let name, let colour):
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(
                        colors: [colour.opacity(0.95), colour.opacity(0.7)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                Image(systemName: name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .padding(1)
        }
    }
}

/// "↩ Open" in the footer.
private struct KeyHint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 17)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.1)))
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.5))
                .lineLimit(1)
        }
    }
}

/// macOS's frosted glass, blurring whatever is behind the window.
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
