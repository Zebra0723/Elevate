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
            if model.inAnswerMode {
                divider
                CommandAnswers(model: model)
            } else {
                if model.showsSelectionBanner, let selected = model.selectedText {
                    SelectionBanner(selected: selected)
                }
                if !model.results.isEmpty {
                    divider
                    list
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .frame(width: CommandLayout.width, height: CommandLayout.height(for: model), alignment: .top)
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

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }

    // MARK: - Search field

    private var placeholder: String {
        if model.inAnswerMode {
            return model.replaceTarget != nil ? "Tell it what to change…" : "Ask a follow-up…"
        }
        if model.selectedText != nil {
            return "What should happen to the selected text?"
        }
        return model.offersAI
            ? "Search apps, orders, or ask Apple Intelligence…"
            : "Search apps, orders, actions, or do maths…"
    }

    private var field: some View {
        HStack(spacing: 12) {
            if model.inAnswerMode || model.selectedText != nil {
                IntelligenceGlyph(size: 19)
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            TextField(
                "",
                text: $model.query,
                prompt: Text(placeholder)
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
        HStack(spacing: 14) {
            if model.inAnswerMode {
                answerFooter
            } else {
                searchFooter
            }
        }
        .padding(.horizontal, 16)
        .frame(height: CommandLayout.footerHeight)
        .background(Color.white.opacity(0.045))
    }

    @ViewBuilder
    private var searchFooter: some View {
        let selected = model.results.indices.contains(model.selection) ? model.results[model.selection] : nil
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

    @ViewBuilder
    private var answerFooter: some View {
        HStack(spacing: 6) {
            IntelligenceGlyph(size: 10)
            Text("Apple Intelligence · on this Mac")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.55))
        }
        Spacer(minLength: 0)
        if model.answering {
            KeyHint(keys: "esc", label: "Stop")
        } else {
            if !model.query.trimmingCharacters(in: .whitespaces).isEmpty {
                KeyHint(keys: "↩", label: "Ask")
            } else if model.latestAnswer != nil {
                if model.canReplaceSelection {
                    KeyHint(keys: "↩", label: model.returnReplaces ? "Replace" : "Copy")
                    KeyHint(keys: "⌘↩", label: model.returnReplaces ? "Copy" : "Replace")
                } else {
                    KeyHint(keys: "↩", label: "Copy")
                }
            }
            KeyHint(keys: "esc", label: model.query.isEmpty ? "Back" : "Clear")
        }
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
        case .intelligence(let name):
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(IntelligenceGlyph.gradient)
                Image(systemName: IntelligenceGlyph.symbol(name))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .padding(1)
        }
    }
}

/// Apple Intelligence's glowing colours, on a symbol.
struct IntelligenceGlyph: View {
    let size: CGFloat
    var name = "apple.intelligence"

    static let colours: [Color] = [
        Color(red: 1.0, green: 0.62, blue: 0.24),
        Color(red: 0.98, green: 0.33, blue: 0.55),
        Color(red: 0.69, green: 0.38, blue: 0.98),
        Color(red: 0.29, green: 0.56, blue: 1.0),
    ]

    static let gradient = LinearGradient(colors: colours, startPoint: .topLeading, endPoint: .bottomTrailing)

    /// The Apple Intelligence symbol is only on newer macOS; sparkles
    /// stand in for it before that.
    static func symbol(_ name: String) -> String {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : "sparkles"
    }

    var body: some View {
        Image(systemName: Self.symbol(name))
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(Self.gradient)
    }
}

/// "Selected in Notes: “…”" under the field, when fn Space was pressed
/// with text selected.
private struct SelectionBanner: View {
    let selected: SelectedText

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.cursor")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.5))
            Text(selected.appName.map { "Selected in \($0):" } ?? "Selected:")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.6))
                .fixedSize()
            Text("“" + Self.oneLine(selected.text) + "”")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.45))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            Text("\(selected.text.count) characters")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.3))
                .fixedSize()
        }
        .padding(.horizontal, 20)
        .frame(height: CommandLayout.bannerHeight)
        .background(Color.white.opacity(0.03))
    }

    static func oneLine(_ text: String) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return String(flat.prefix(160))
    }
}

/// Apple Intelligence's answers, newest at the bottom, scrolling as they're
/// written.
private struct CommandAnswers: View {
    @ObservedObject var model: CommandModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(model.exchanges) { exchange in
                        AnswerBlock(
                            exchange: exchange,
                            writing: model.answering && exchange.id == model.exchanges.last?.id
                        )
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: CommandLayout.answerHeight)
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: model.exchanges) { _, _ in
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }
}

/// One question and its answer.
private struct AnswerBlock: View {
    let exchange: AIExchange
    let writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(exchange.question)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.5))
                .lineLimit(2)
            if let error = exchange.error {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.orange)
                    Text(error)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if exchange.answer.isEmpty {
                HStack(spacing: 8) {
                    if writing {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                            .frame(width: 14, height: 14)
                        Text("Thinking…")
                    } else {
                        Text("Stopped.")
                    }
                }
                .font(.system(size: 13.5))
                .foregroundStyle(Color.white.opacity(0.45))
            } else {
                Text("\(Text(Self.styled(exchange.answer)))\(Text(writing ? " ▍" : "").foregroundColor(Color.white.opacity(0.5)))")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// **Bold** and *italic* shown as such; everything else as written.
    static func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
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
