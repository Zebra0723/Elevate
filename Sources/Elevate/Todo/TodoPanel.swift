import AppKit
import CoreGraphics
import SwiftUI

enum TodoLayout {
    static let width: CGFloat = 580
    static let height: CGFloat = 660
    static let corner: CGFloat = 26
}

/// A floating glass panel that takes typing without pulling you out of
/// the app you're in, like Elevate Command.
final class TodoPanel: NSPanel {
    static func make() -> TodoPanel {
        let panel = TodoPanel(
            contentRect: NSRect(x: 0, y: 0, width: TodoLayout.width, height: TodoLayout.height),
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
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Opens and closes the To-Do panel, including by itself when the Mac
/// wakes up or is unlocked.
@MainActor
final class TodoController: NSObject, NSWindowDelegate {
    static let shared = TodoController()

    private(set) lazy var model = TodoViewModel(store: TodoStore.shared)
    private var panel: TodoPanel?
    private var keyMonitor: Any?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var lastAutoShow: Date?
    private var pendingShow: Task<Void, Never>?
    private var retakes = 0

    var isVisible: Bool { panel?.isVisible == true }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show(section: TodoSection? = nil) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        model.prepare(section: section)
        if !panel.isVisible { place(panel) }
        retakes = 0
        panel.makeKeyAndOrderFront(nil)
        model.focus()
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.model.focus() }
        }
        startKeyMonitor()
    }

    /// Opens on the page a to-do is on, with it open for editing.
    func show(item id: UUID) {
        guard let item = model.store.items.first(where: { $0.id == id }) else {
            show()
            return
        }
        show(section: model.page(of: item))
        model.expanded = id
    }

    func hide() {
        stopKeyMonitor()
        panel?.orderOut(nil)
        model.closed()
    }

    // MARK: - Showing itself after wake

    /// Watches for the Mac waking and being unlocked.
    func watchForWake() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.woke(after: 0.8) }
        }))
        let distributed = DistributedNotificationCenter.default()
        observers.append((distributed, distributed.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.woke(after: 0.4, unlocked: true) }
        }))
    }

    /// Straight after the Mac starts up, too.
    func showIfJustStarted() {
        guard AppSettings.shared.todoOnWake, ProcessInfo.processInfo.systemUptime < 300 else { return }
        woke(after: 2)
    }

    private func woke(after delay: Double, unlocked: Bool = false) {
        guard AppSettings.shared.todoOnWake else { return }
        pendingShow?.cancel()
        pendingShow = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            guard let self, !Task.isCancelled else { return }
            // Still on the lock screen: wait for the unlock instead.
            guard !Self.screenIsLocked else { return }
            if self.isVisible {
                // Already up from before the lock: take the keyboard back.
                self.panel?.makeKeyAndOrderFront(nil)
                self.model.focus()
                return
            }
            // Unlocking always counts; waking the screen again soon after
            // putting the list away doesn't.
            let cooldown: TimeInterval = unlocked ? 20 : 120
            if let last = self.lastAutoShow, Date().timeIntervalSince(last) < cooldown { return }
            self.lastAutoShow = Date()
            self.show(section: .today)
        }
    }

    private static var screenIsLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    // MARK: - Window

    private func makePanel() -> TodoPanel {
        let panel = TodoPanel.make()
        panel.delegate = self
        let host = NSHostingView(rootView: TodoView(model: model, store: model.store))
        host.sizingOptions = []
        panel.contentView = host
        model.onClose = { [weak self] in self?.hide() }
        return panel
    }

    /// In the middle of the screen with the pointer, a touch above centre.
    private func place(_ panel: TodoPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let height = min(TodoLayout.height, area.height - 40)
        let frame = NSRect(
            x: (area.midX - TodoLayout.width / 2).rounded(),
            y: (area.midY - height / 2 + area.height * 0.04).rounded(),
            width: TodoLayout.width,
            height: height
        )
        panel.setFrame(frame, display: true)
    }

    /// Clicking anywhere else puts it away, like Spotlight. Locking, or
    /// the login window finishing an unlock, only borrows the keyboard, so
    /// then it stays up and takes it back.
    func windowDidResignKey(_ notification: Notification) {
        if Self.screenIsLocked || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow" {
            retakeKey()
            return
        }
        hide()
    }

    private func retakeKey() {
        guard retakes < 20 else { return }
        retakes += 1
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, let panel = self.panel, panel.isVisible, !panel.isKeyWindow else { return }
            if Self.screenIsLocked || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow" {
                self.retakeKey()
                return
            }
            panel.makeKeyAndOrderFront(nil)
            self.model.focus()
        }
    }

    // MARK: - Keys

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let code = event.keyCode
            let flags = event.modifierFlags
            let characters = event.charactersIgnoringModifiers
            let window = event.window
            let handled = MainActor.assumeIsolated {
                self?.handleKey(code, flags: flags, characters: characters, in: window) ?? false
            }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    private func handleKey(_ code: UInt16, flags: NSEvent.ModifierFlags, characters: String?, in window: NSWindow?) -> Bool {
        guard let panel, window === panel else { return false }
        let modifiers = flags.intersection(.deviceIndependentFlagsMask)
        if code == 53 { // esc: stop editing, clear what's typed, then close
            if !model.escape() { hide() }
            return true
        }
        if modifiers == .command, let key = characters?.lowercased() {
            switch key {
            case "w":
                hide()
                return true
            case "1", "2", "3", "4":
                let sections: [TodoSection] = [.today, .upcoming, .anytime, .done]
                model.select(sections[(Int(key) ?? 1) - 1])
                return true
            case "n", "l":
                model.focus()
                return true
            default:
                break
            }
        }
        return EditKeys.handle(flags: flags, characters: characters)
    }
}

/// ⌘C, ⌘V, ⌘X, ⌘A, ⌘Z and ⇧⌘Z in Elevate's panels. Elevate has no Edit
/// menu (it lives in the menu bar), so the text fields need a hand.
enum EditKeys {
    @MainActor
    static func handle(flags: NSEvent.ModifierFlags, characters: String?) -> Bool {
        let modifiers = flags.intersection(.deviceIndependentFlagsMask)
        guard let key = characters?.lowercased(), modifiers.contains(.command) else { return false }
        let plain = modifiers == .command
        let shifted = modifiers == NSEvent.ModifierFlags([.command, .shift])
        var action: Selector?
        if plain, key == "c" { action = #selector(NSText.copy(_:)) }
        if plain, key == "v" { action = #selector(NSText.paste(_:)) }
        if plain, key == "x" { action = #selector(NSText.cut(_:)) }
        if plain, key == "a" { action = #selector(NSText.selectAll(_:)) }
        if plain, key == "z" { action = Selector(("undo:")) }
        if shifted, key == "z" { action = Selector(("redo:")) }
        guard let action else { return false }
        return NSApp.sendAction(action, to: nil, from: nil)
    }
}
