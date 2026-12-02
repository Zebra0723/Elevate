import AppKit
import SwiftUI

/// Owns the notch panel: places it over the notch, keeps it there when
/// displays change, and works out when the pointer is on the notch.
///
/// The panel is a fixed canvas big enough for the expanded notch. It ignores
/// the mouse except while the pointer is over the visible shape, so the menu
/// bar and windows underneath keep working.
@MainActor
final class NotchController {
    static let canvasSize = CGSize(width: 780, height: 320)

    private let viewModel: NotchViewModel
    private var panel: NotchPanel?
    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
    }

    func start() {
        layout()

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let clicked = event.type == .leftMouseDown
            MainActor.assumeIsolated {
                self?.trackMouse()
                if clicked { self?.clickedElsewhere() }
            }
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.trackMouse() }
            return event
        }) {
            monitors.append(monitor)
        }

        // Safety net for when the notch changes size under a still pointer.
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackMouse() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel?.orderFrontRegardless() }
        })
    }

    /// Puts the panel at the top centre of the notch screen.
    func layout() {
        guard let target = Self.preferredScreen() else { return }
        screen = target

        if let notch = target.notchSize {
            viewModel.hasPhysicalNotch = true
            viewModel.notchSize = notch
        } else {
            viewModel.hasPhysicalNotch = false
            viewModel.notchSize = CGSize(width: 200, height: max(30, target.menuBarHeight))
        }

        let size = Self.canvasSize
        let frame = NSRect(
            x: (target.frame.midX - size.width / 2).rounded(),
            y: target.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
        let panel = self.panel ?? makePanel(frame: frame)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func makePanel(frame: NSRect) -> NotchPanel {
        let panel = NotchPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.configure()
        let host = NotchHostingView(rootView: NotchRootView(viewModel: viewModel))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        return panel
    }

    /// The built-in notched display if there is one, otherwise the main display.
    static func preferredScreen() -> NSScreen? {
        let screens = NSScreen.screens
        return screens.first(where: { $0.notchSize != nil })
            ?? screens.first(where: { $0.isBuiltIn })
            ?? NSScreen.main
            ?? screens.first
    }

    // MARK: - Pointer

    private func trackMouse() {
        guard let panel, let screen else { return }
        let inside = hitRect(on: screen).contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == inside {
            panel.ignoresMouseEvents = !inside
        }
        viewModel.setHovering(inside)
    }

    /// A click in another app closes the open notch (it may have been opened
    /// from the menu bar, without the pointer ever being on it).
    private func clickedElsewhere() {
        guard viewModel.mode == .expanded, let screen,
              !hitRect(on: screen).contains(NSEvent.mouseLocation) else { return }
        viewModel.close()
    }

    /// The visible notch in screen coordinates, with a little slack around it.
    private func hitRect(on screen: NSScreen) -> NSRect {
        let body = viewModel.bodySize
        let width = body.width + viewModel.topRadius * 2
        let slack: CGFloat = viewModel.mode == .expanded ? 14 : 6
        return NSRect(
            x: screen.frame.midX - width / 2 - slack,
            y: screen.frame.maxY - body.height - slack,
            width: width + slack * 2,
            height: body.height + slack * 2
        )
    }
}
