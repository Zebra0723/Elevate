import AppKit
import SwiftUI

/// Sizes shared by the panel and the view, so the window always fits.
enum CommandLayout {
    static let width: CGFloat = 640
    static let fieldHeight: CGFloat = 58
    static let rowHeight: CGFloat = 46
    static let listPadding: CGFloat = 6
    static let footerHeight: CGFloat = 32
    static let corner: CGFloat = 18

    static func height(rows: Int) -> CGFloat {
        let list = rows > 0 ? 1 + CGFloat(rows) * rowHeight + listPadding * 2 : 0
        return fieldHeight + list + footerHeight
    }
}

/// A floating panel that takes typing without bringing Elevate to the front,
/// so the app you were using stays active underneath, like Spotlight.
final class CommandPanel: NSPanel {
    static func make() -> CommandPanel {
        let panel = CommandPanel(
            contentRect: NSRect(x: 0, y: 0, width: CommandLayout.width, height: CommandLayout.height(rows: 0)),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.configure()
        return panel
    }

    private func configure() {
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .modalPanel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Opens and closes Elevate Command, and handles ↑ ↓ ↩ and esc.
@MainActor
final class CommandController: NSObject, NSWindowDelegate {
    let model: CommandModel
    private var panel: CommandPanel?
    private var keyMonitor: Any?
    /// The top edge stays put as the list grows and shrinks.
    private var top: CGFloat = 0

    init(model: CommandModel) {
        self.model = model
        super.init()
        model.onClose = { [weak self] in self?.hide() }
        model.onResultsChange = { [weak self] rows in self?.fit(rows: rows) }
    }

    var isVisible: Bool { panel?.isVisible == true }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        model.prepare()
        place(panel)
        panel.makeKeyAndOrderFront(nil)
        model.focus()
        // Once more after SwiftUI has caught up with the key window.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.model.focus() }
        }
        startKeyMonitor()
    }

    func hide() {
        stopKeyMonitor()
        panel?.orderOut(nil)
    }

    // MARK: - Window

    private func makePanel() -> CommandPanel {
        let panel = CommandPanel.make()
        panel.delegate = self
        let host = NSHostingView(rootView: CommandView(model: model))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    /// On the screen with the pointer, a little above the middle.
    private func place(_ panel: CommandPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        top = area.maxY - area.height * 0.2
        let height = CommandLayout.height(rows: model.results.count)
        let frame = NSRect(
            x: (area.midX - CommandLayout.width / 2).rounded(),
            y: (top - height).rounded(),
            width: CommandLayout.width,
            height: height
        )
        panel.setFrame(frame, display: true)
    }

    private func fit(rows: Int) {
        guard let panel, panel.isVisible else { return }
        let height = CommandLayout.height(rows: rows)
        guard abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = (top - height).rounded()
        frame.size.height = height
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    // MARK: - Keys

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let code = event.keyCode
            let window = event.window
            let handled = MainActor.assumeIsolated { self?.handleKey(code, in: window) ?? false }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    private func handleKey(_ code: UInt16, in window: NSWindow?) -> Bool {
        guard let panel, window === panel else { return false }
        switch code {
        case 125: // ↓
            model.move(1)
        case 126: // ↑
            model.move(-1)
        case 36, 76: // Return, Enter
            model.runSelected()
        case 53: // esc clears what's typed first, then closes
            if model.query.isEmpty {
                hide()
            } else {
                model.query = ""
            }
        default:
            return false
        }
        return true
    }
}
