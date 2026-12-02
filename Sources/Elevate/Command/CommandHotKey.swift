import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// The keys that open Elevate Command.
enum CommandShortcut: String, CaseIterable, Identifiable {
    case fnSpace
    case optionSpace
    case controlSpace
    case optionCommandSpace
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fnSpace: return "fn Space"
        case .optionSpace: return "⌥ Space"
        case .controlSpace: return "⌃ Space"
        case .optionCommandSpace: return "⌥⌘ Space"
        case .off: return "Off"
        }
    }

    /// fn can't be used by macOS's ordinary shortcut system, so Elevate
    /// watches the keyboard for it, which needs Accessibility permission.
    var needsAccessibility: Bool { self == .fnSpace }

    var carbonModifiers: UInt32? {
        switch self {
        case .optionSpace: return UInt32(optionKey)
        case .controlSpace: return UInt32(controlKey)
        case .optionCommandSpace: return UInt32(optionKey | cmdKey)
        case .fnSpace, .off: return nil
        }
    }
}

/// Listens for the Elevate Command shortcut, anywhere in macOS.
@MainActor
final class CommandHotKey: ObservableObject {
    enum State: Equatable {
        case off
        case ready
        /// fn Space is waiting for Accessibility permission.
        case needsAccessibility
        /// Another app already uses the shortcut.
        case taken
    }

    static let shared = CommandHotKey()

    @Published private(set) var state: State = .off
    var onPress: (@MainActor () -> Void)?

    private var shortcut: CommandShortcut = .off
    private var carbonRef: EventHotKeyRef?
    private var carbonHandlerInstalled = false
    private var permissionTimer: Timer?

    private static let askedKey = "commandAccessibilityAsked"

    func apply(_ shortcut: CommandShortcut) {
        stop()
        self.shortcut = shortcut
        switch shortcut {
        case .off:
            state = .off
        case .fnSpace:
            startFnSpace()
        default:
            startCarbon(modifiers: shortcut.carbonModifiers ?? 0)
        }
    }

    fileprivate func fire() {
        onPress?()
    }

    private func stop() {
        if let carbonRef {
            UnregisterEventHotKey(carbonRef)
            self.carbonRef = nil
        }
        FnSpaceTap.stop()
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    // MARK: - ⌥ Space and friends (no permission needed)

    private func startCarbon(modifiers: UInt32) {
        if !carbonHandlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ -> OSStatus in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { CommandHotKey.shared.fire() }
                }
                return noErr
            }, 1, &spec, nil, nil)
            carbonHandlerInstalled = status == noErr
        }
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x454C_5654), id: 1) // "ELVT"
        let status = RegisterEventHotKey(UInt32(kVK_Space), modifiers, id, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            carbonRef = ref
            state = .ready
        } else {
            state = .taken
        }
    }

    // MARK: - fn Space (needs Accessibility)

    private func startFnSpace() {
        if AXIsProcessTrusted(), FnSpaceTap.start() {
            state = .ready
            return
        }
        state = .needsAccessibility
        // Ask once, with macOS's own prompt; after that, Customise has a button.
        if !UserDefaults.standard.bool(forKey: Self.askedKey) {
            UserDefaults.standard.set(true, forKey: Self.askedKey)
            Self.promptForAccessibility()
        }
        // Start as soon as it's allowed in System Settings.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.shortcut == .fnSpace, AXIsProcessTrusted(), FnSpaceTap.start() else { return }
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
                self.state = .ready
            }
        }
    }

    /// macOS's "Elevate would like to control this computer" prompt.
    static func promptForAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    var statusText: String {
        switch state {
        case .off: return "Off"
        case .ready: return "Ready"
        case .needsAccessibility: return "Waiting for Accessibility permission"
        case .taken: return "Another app already uses this shortcut"
        }
    }
}

/// Watches key presses for fn + Space and keeps that one from reaching the
/// app in front. Every other key passes straight through, untouched.
enum FnSpaceTap {
    private static var port: CFMachPort?
    private static var source: CFRunLoopSource?
    /// The Space we took on key down; take its key up too.
    private static var swallowKeyUp = false
    /// After fn Space, fn's release is held back as well, so macOS doesn't
    /// take it for a tap of 🌐 on its own (which can open the emoji picker).
    private static var swallowFnRelease = false

    private static let spaceKey: Int64 = 49

    static func start() -> Bool {
        if port != nil { return true }
        let mask = CGEventMask(
            (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        )
        let callback: CGEventTapCallBack = { _, type, event, _ in
            FnSpaceTap.handle(type, event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: nil
        ) else { return false }
        let loopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        port = tap
        source = loopSource
        return true
    }

    static func stop() {
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        port = nil
        source = nil
        swallowKeyUp = false
        swallowFnRelease = false
    }

    private static func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS switches slow taps off; switch it straight back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if type == .flagsChanged {
            if swallowFnRelease, !event.flags.contains(.maskSecondaryFn) {
                swallowFnRelease = false
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
        guard event.getIntegerValueField(.keyboardEventKeycode) == spaceKey else {
            // Another key with fn held: macOS won't see a lone 🌐 tap anyway.
            if type == .keyDown { swallowFnRelease = false }
            return Unmanaged.passUnretained(event)
        }
        if type == .keyUp {
            if swallowKeyUp {
                swallowKeyUp = false
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
        let flags = event.flags
        let others: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        guard type == .keyDown, flags.contains(.maskSecondaryFn), flags.intersection(others).isEmpty else {
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { CommandHotKey.shared.fire() }
            }
        }
        swallowKeyUp = true
        swallowFnRelease = true
        return nil
    }
}
