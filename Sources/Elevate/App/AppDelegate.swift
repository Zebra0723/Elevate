import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var controller: NotchController?
    private var nowPlaying: NowPlayingService?
    private var battery: BatteryService?
    private var viewModel: NotchViewModel?
    private let notchAppGuard = NotchAppGuard()

    static let updateCommand =
        "bash <(curl -fsSL https://raw.githubusercontent.com/Zebra0723/Elevate/claude/compassionate-hopper-knznkm/scripts/install-mac.sh)"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let nowPlaying = NowPlayingService()
        let battery = BatteryService()
        let viewModel = NotchViewModel(nowPlaying: nowPlaying, battery: battery)
        let controller = NotchController(viewModel: viewModel)

        self.nowPlaying = nowPlaying
        self.battery = battery
        self.viewModel = viewModel
        self.controller = controller

        notchAppGuard.start()
        controller.start()
        nowPlaying.start()
        battery.start()
        setUpStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        nowPlaying?.stop()
    }

    // MARK: - Menu bar icon

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Elevate")
            image?.isTemplate = true
            button.image = image
            if image == nil { button.title = "E" }
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        menu.addItem(disabled("Elevate \(version)"))
        menu.addItem(.separator())
        menu.addItem(action("Open Notch", #selector(openNotch)))
        menu.addItem(toggle("Open on Hover", Prefs.openOnHover, #selector(toggleOpenOnHover)))
        menu.addItem(toggle("Haptic Feedback", Prefs.haptics, #selector(toggleHaptics)))
        menu.addItem(toggle("Launch at Login", SMAppService.mainApp.status == .enabled, #selector(toggleLaunchAtLogin)))
        menu.addItem(toggle("Quit Other Notch Apps", Prefs.quitOtherNotchApps, #selector(toggleQuitOthers)))
        menu.addItem(.separator())
        menu.addItem(disabled("Now Playing: \(nowPlaying?.statusText ?? "Off")"))
        menu.addItem(action("Copy Update Command", #selector(copyUpdateCommand)))
        menu.addItem(.separator())
        menu.addItem(action("Quit Elevate", #selector(quit), key: "q"))
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    private func toggle(_ title: String, _ isOn: Bool, _ selector: Selector) -> NSMenuItem {
        let item = action(title, selector)
        item.state = isOn ? .on : .off
        return item
    }

    @objc private func openNotch() {
        viewModel?.open()
    }

    @objc private func toggleOpenOnHover() {
        Prefs.openOnHover.toggle()
    }

    @objc private func toggleQuitOthers() {
        Prefs.quitOtherNotchApps.toggle()
        if Prefs.quitOtherNotchApps { notchAppGuard.start() }
    }

    @objc private func toggleHaptics() {
        Prefs.haptics.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func copyUpdateCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.updateCommand, forType: .string)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
