import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var controller: NotchController?
    private var nowPlaying: NowPlayingService?
    private var battery: BatteryService?
    private var orders: OrderTrackService?
    private var tennis: TennisBotService?
    private var lyrics: LyricsService?
    private var screenshots: ScreenshotService?
    private var viewModel: NotchViewModel?
    private var command: CommandController?
    private var headphones: HeadphonesService?

    static let updateCommand =
        "bash <(curl -fsSL https://raw.githubusercontent.com/Zebra0723/Elevate/claude/compassionate-hopper-knznkm/scripts/install-mac.sh)"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let nowPlaying = NowPlayingService()
        let battery = BatteryService()
        let orders = OrderTrackService()
        let tennis = TennisBotService()
        let lyrics = LyricsService(nowPlaying: nowPlaying)
        let screenshots = ScreenshotService()
        let viewModel = NotchViewModel(
            nowPlaying: nowPlaying,
            battery: battery,
            orders: orders,
            tennis: tennis,
            lyrics: lyrics,
            screenshots: screenshots
        )
        let controller = NotchController(viewModel: viewModel)

        self.nowPlaying = nowPlaying
        self.battery = battery
        self.orders = orders
        self.tennis = tennis
        self.lyrics = lyrics
        self.screenshots = screenshots
        self.viewModel = viewModel
        self.controller = controller

        NotchAppGuard.shared.start()
        controller.start()
        nowPlaying.start()
        battery.start()
        orders.start()
        tennis.start()
        lyrics.start()
        screenshots.start()
        SettingsWindowController.shared.orders = orders
        SettingsWindowController.shared.tennis = tennis
        SettingsWindowController.shared.screenshots = screenshots

        let command = CommandController(model: CommandModel(notch: viewModel))
        self.command = command
        CommandHotKey.shared.onPress = { [weak command] in command?.toggle() }
        CommandHotKey.shared.apply(AppSettings.shared.commandShortcut)
        SettingsWindowController.shared.openCommand = { [weak command] in command?.show() }
        // "Explain with Apple Intelligence" on a screenshot opens fn Space's
        // answer view, once the menu it came from has closed.
        screenshots.onExplain = { [weak command] item in
            onMain { command?.explain(item) }
        }

        // To-Do: opens itself when the Mac wakes; timed to-dos pop out of the notch.
        let todos = TodoStore.shared
        todos.onDue = { [weak viewModel] item, more in
            viewModel?.remind(todo: item, more: more)
        }
        todos.start()
        viewModel.onOpenTodo = { TodoController.shared.show(section: .today) }
        TodoController.shared.watchForWake()
        TodoController.shared.showIfJustStarted()
        SettingsWindowController.shared.openTodo = { TodoController.shared.show(section: .today) }

        // Headphones: the AirPods-style card when they connect.
        let headphones = HeadphonesService()
        self.headphones = headphones
        headphones.onConnect = { [weak viewModel] device in viewModel?.headphonesConnected(device) }
        headphones.onBattery = { [weak viewModel] device in viewModel?.headphonesBattery(device) }
        headphones.onDisconnect = { [weak viewModel] device in viewModel?.headphonesDisconnected(device) }
        headphones.onLowBattery = { [weak viewModel] device in viewModel?.headphonesLow(device) }
        if AppSettings.shared.headphonesPopups { headphones.start() }
        SettingsWindowController.shared.headphones = headphones
        SettingsWindowController.shared.testHeadphones = { [weak viewModel, weak headphones] in
            viewModel?.testHeadphones(headphones?.first)
        }

        setUpStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        nowPlaying?.stop()
        TodoStore.shared.saveNow()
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
        let shortcut = AppSettings.shared.commandShortcut
        menu.addItem(action(
            shortcut == .off ? "Elevate Command" : "Elevate Command (\(shortcut.label))",
            #selector(openCommand)
        ))
        if CommandHotKey.shared.state == .needsAccessibility {
            menu.addItem(action("Allow \(shortcut.label) in Accessibility…", #selector(openAccessibility)))
        }
        let todos = TodoStore.shared
        let today = todos.count(.today)
        menu.addItem(action(today == 0 ? "To-Do List" : "To-Do List (\(today) today)", #selector(openTodo)))
        menu.addItem(action("Customise…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(disabled("Now Playing: \(nowPlaying?.statusText ?? "Off")"))
        if AppSettings.shared.lyricsEnabled, let lyrics {
            menu.addItem(disabled("Lyrics: \(lyrics.statusText)"))
        }
        if AppSettings.shared.ordersEnabled, let orders {
            menu.addItem(action("Orders: \(orders.statusText)", #selector(openOrders)))
        }
        if AppSettings.shared.tennisEnabled, let tennis {
            menu.addItem(action("Tennis: \(tennis.statusText)", #selector(openTennis)))
        }
        if AppSettings.shared.screenshotsEnabled, let screenshots {
            menu.addItem(action("Screenshots: \(screenshots.statusText)", #selector(openScreenshots)))
        }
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

    @objc private func openNotch() {
        viewModel?.open()
    }

    @objc private func openCommand() {
        command?.show()
    }

    @objc private func openTodo() {
        TodoController.shared.show(section: .today)
    }

    @objc private func openAccessibility() {
        CommandHotKey.openAccessibilitySettings()
    }

    @objc private func openOrders() {
        viewModel?.open(to: .orders)
    }

    @objc private func openTennis() {
        viewModel?.open(to: .tennis)
    }

    @objc private func openScreenshots() {
        if case .noAccess = screenshots?.status {
            ScreenshotService.openPrivacySettings()
        } else {
            viewModel?.open(to: .screenshots)
        }
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func copyUpdateCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.updateCommand, forType: .string)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
