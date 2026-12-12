import AppKit
import Combine
import ServiceManagement
import SwiftUI

/// The Customise window, opened from the menu bar icon or the gear in the notch.
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    /// The app's live OrderTrack reader, for the status line.
    var orders: OrderTrackService?
    /// The app's live TennisTVBot reader, for the status line and token.
    var tennis: TennisBotService?
    /// The app's live screenshot watcher, for the status line.
    var screenshots: ScreenshotService?
    /// Opens Elevate Command, for "Try It".
    var openCommand: (@MainActor () -> Void)?
    /// Opens the To-Do panel.
    var openTodo: (@MainActor () -> Void)?
    /// The app's live headphones watcher, for the status line.
    var headphones: HeadphonesService?
    /// Shows the headphones card, for "Test".
    var testHeadphones: (@MainActor () -> Void)?
    private var window: NSWindow?

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsView.width, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Customise Elevate"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(liveOrders: orders, liveTennis: tennis, liveShots: screenshots))
        window.center()
        return window
    }
}

enum PreviewState: String, CaseIterable, Identifiable {
    case open
    case music
    case song
    case charging
    case orders
    case newOrder
    case tennis
    case picks
    case screenshot
    case headphones

    var id: String { rawValue }

    var label: String {
        switch self {
        case .open: return "Open"
        case .music: return "Music"
        case .song: return "New song"
        case .charging: return "Charging"
        case .orders: return "Orders"
        case .newOrder: return "New order"
        case .tennis: return "Tennis"
        case .picks: return "New picks"
        case .screenshot: return "Screenshot"
        case .headphones: return "Headphones"
        }
    }
}

/// A pretend notch with sample music, drawn with the real views so every
/// setting shows up in it immediately.
@MainActor
final class NotchPreviewModel: ObservableObject {
    let nowPlaying: NowPlayingService
    let battery: BatteryService
    let orders: OrderTrackService
    let tennis: TennisBotService
    let lyrics: LyricsService
    let screenshots: ScreenshotService
    let viewModel: NotchViewModel
    let sampleOrders = SampleOrders.summary()
    let sampleTennis = SampleTennis.summary()

    init() {
        nowPlaying = NowPlayingService()
        battery = BatteryService()
        orders = OrderTrackService()
        tennis = TennisBotService()
        lyrics = LyricsService(nowPlaying: nowPlaying)
        screenshots = ScreenshotService()
        viewModel = NotchViewModel(
            nowPlaying: nowPlaying,
            battery: battery,
            orders: orders,
            tennis: tennis,
            lyrics: lyrics,
            screenshots: screenshots
        )
        viewModel.notchSize = CGSize(width: 185, height: 32)
        battery.setPreview(percent: 82, charging: true)
        nowPlaying.setPreview(track: SampleMusic.track(), artwork: SampleMusic.artwork())
        orders.setPreview(sampleOrders)
        tennis.setPreview(sampleTennis)
        lyrics.setPreview(SampleMusic.lyrics(), at: SampleMusic.track().elapsed)
        screenshots.setPreview(SampleShots.items())
        show(.open)
    }

    func show(_ state: PreviewState) {
        let track = SampleMusic.track()
        switch state {
        case .open:
            viewModel.applyPreview(hovering: true, expanded: true, music: true)
        case .music:
            viewModel.applyPreview(music: true)
        case .song:
            viewModel.applyPreview(alert: .nowPlaying(title: track.title, artist: track.artist), music: true)
        case .charging:
            viewModel.applyPreview(alert: .pluggedIn(percent: 82), music: true)
        case .orders:
            viewModel.applyPreview(hovering: true, expanded: true, music: true, tab: .orders)
        case .newOrder:
            if let order = sampleOrders.recent.first {
                viewModel.applyPreview(alert: .newOrder(order, count: 1), music: true)
            }
        case .tennis:
            viewModel.applyPreview(hovering: true, expanded: true, music: true, tab: .tennis)
        case .picks:
            if let picks = sampleTennis.picks {
                viewModel.applyPreview(alert: .tennisPicks(picks), music: true)
            }
        case .screenshot:
            if let shot = screenshots.recent.first {
                viewModel.applyPreview(alert: .screenshot(shot), music: true)
            }
        case .headphones:
            viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
                address: "preview",
                name: "Bose QC Headphones",
                battery: 80,
                kind: .connected
            )), music: true)
        }
    }
}

struct NotchPreview: View {
    @ObservedObject var model: NotchPreviewModel
    var scale: CGFloat = 0.62

    var body: some View {
        let canvas = NotchController.canvasSize
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.36, blue: 0.58), Color(red: 0.80, green: 0.55, blue: 0.60)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Rectangle()
                .fill(Color.white.opacity(0.22))
                .frame(height: model.viewModel.notchSize.height * scale)
            NotchRootView(viewModel: model.viewModel)
                .frame(width: canvas.width, height: canvas.height)
                .scaleEffect(scale, anchor: .top)
                .frame(width: canvas.width * scale, height: canvas.height * scale, alignment: .top)
                .allowsHitTesting(false)
        }
        .frame(height: canvas.height * scale)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SettingsView: View {
    static let width: CGFloat = 600

    var liveOrders: OrderTrackService?
    var liveTennis: TennisBotService?
    var liveShots: ScreenshotService?
    @ObservedObject var settings = AppSettings.shared
    @StateObject var preview = NotchPreviewModel()
    @State var previewState: PreviewState = .open
    @State var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                NotchPreview(model: preview)
                Picker("Preview", selection: $previewState) {
                    ForEach(PreviewState.allCases) { state in
                        Text(state.label).tag(state)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 240)
            }
            .padding(.horizontal, 20)
            .padding(.top, 36)
            .padding(.bottom, 4)

            Form {
                Section("Look") {
                    Picker("Colour", selection: $settings.accentSource) {
                        Text("Match album art").tag(AccentSource.album)
                        Text("My colour").tag(AccentSource.custom)
                    }
                    if settings.accentSource == .custom {
                        ColorPicker("My colour", selection: $settings.customAccent, supportsOpacity: false)
                    }
                    Picker("Music visualiser", selection: $settings.visualizer) {
                        ForEach(VisualizerStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }
                    Picker("Open notch size", selection: $settings.size) {
                        ForEach(NotchScale.allCases) { scale in
                            Text(scale.label).tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Corner roundness") {
                        Slider(value: $settings.roundness, in: 14...48)
                    }
                    Toggle("Album colour glow", isOn: $settings.albumGlow)
                    TextField("Header text", text: $settings.headerLabel, prompt: Text("Elevate"))
                    Toggle("Show clock", isOn: $settings.showClock)
                    if settings.showClock {
                        Toggle("24-hour clock", isOn: $settings.use24HourClock)
                    }
                    Toggle("Battery in header", isOn: $settings.showBatteryInHeader)
                    LabeledContent("Animation speed") {
                        HStack {
                            Slider(value: $settings.animationSpeed, in: 0.6...2)
                            Text(String(format: "%.1f×", settings.animationSpeed))
                                .monospacedDigit()
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                }

                Section {
                    Toggle("Show music beside the camera", isOn: $settings.showCompactMusic)
                    Toggle("Pop up when the song changes", isOn: $settings.songChangePopup)
                    Toggle("Lyrics", isOn: $settings.lyricsEnabled)
                    Group {
                        Toggle("Lyrics under the notch while playing", isOn: $settings.lyricsUnderNotch)
                        Toggle("Lyrics instead of the clock when open", isOn: $settings.lyricsInOpenNotch)
                    }
                    .disabled(!settings.lyricsEnabled)
                } header: {
                    Text("Music")
                } footer: {
                    Text("Synced lyrics come from LRCLIB (lrclib.net), a free, open lyrics database. Elevate sends it the song's title, artist, album and length, and remembers lyrics it has found.")
                }

                Section("Behaviour") {
                    Toggle("Open on hover", isOn: $settings.openOnHover)
                    if settings.openOnHover {
                        LabeledContent("Hover delay") {
                            HStack {
                                Slider(value: $settings.hoverDelay, in: 0...1)
                                Text(String(format: "%.2fs", settings.hoverDelay))
                                    .monospacedDigit()
                                    .frame(width: 44, alignment: .trailing)
                            }
                        }
                    }
                    Toggle("Haptic feedback", isOn: $settings.haptics)
                    Toggle("Quit other notch apps", isOn: Binding(
                        get: { settings.quitOtherNotchApps },
                        set: { enabled in
                            settings.quitOtherNotchApps = enabled
                            if enabled { NotchAppGuard.shared.start() }
                        }
                    ))
                    Toggle("Launch at login", isOn: Binding(
                        get: { launchAtLogin },
                        set: { setLaunchAtLogin($0) }
                    ))
                }

                Section("Alerts") {
                    Toggle("Charging pop-ups", isOn: $settings.chargingAlerts)
                    Toggle("Low battery pop-ups", isOn: $settings.lowBatteryAlerts)
                }

                Section {
                    if let liveOrders {
                        OrderTrackStatusRow(orders: liveOrders)
                    }
                    Toggle("Orders tab in the notch", isOn: $settings.ordersEnabled)
                    Group {
                        Toggle("Pop up for new orders", isOn: $settings.newOrderPopups)
                        Toggle("Remind me about overdue and due-today orders", isOn: $settings.orderReminders)
                        Toggle("Hide money amounts", isOn: $settings.hideMoney)
                    }
                    .disabled(!settings.ordersEnabled)
                } header: {
                    Text("OrderTrack")
                } footer: {
                    Text("Elevate reads your orders from OrderTrack on this Mac and never changes them. Reminders pop up once a day for each late order or payment, while you're using the Mac.")
                }

                Section {
                    if let liveTennis {
                        TennisStatusRow(tennis: liveTennis)
                        TennisTokenRows(tennis: liveTennis)
                    }
                    Toggle("Tennis tab in the notch", isOn: Binding(
                        get: { settings.tennisEnabled },
                        set: { enabled in
                            settings.tennisEnabled = enabled
                            if enabled { liveTennis?.refresh() }
                        }
                    ))
                    Group {
                        Toggle("Pop up when new picks are in", isOn: $settings.tennisPicksPopups)
                        Toggle("Pop up when a bot starts failing", isOn: $settings.tennisFailurePopups)
                    }
                    .disabled(!settings.tennisEnabled)
                } header: {
                    Text("Tennis bot")
                } footer: {
                    Text("TennisTVBot is private on GitHub, so Elevate needs a token to read it. Make a fine-grained token with access to only TennisTVBot, and give it Contents: Read-only and Actions: Read and write (write is just for Run now). It's kept in your Keychain. If you're signed in to the GitHub CLI, Elevate uses that instead and you can skip the token.")
                }

                Section {
                    if let liveShots {
                        ScreenshotStatusRow(shots: liveShots)
                    }
                    Toggle("Pop up when I take a screenshot", isOn: $settings.screenshotsEnabled)
                    Toggle("Screenshots tab in the notch", isOn: $settings.screenshotsTab)
                        .disabled(!settings.screenshotsEnabled)
                } header: {
                    Text("Screenshots")
                } footer: {
                    Text("Drag a screenshot from the notch into any app, or click it to copy. Elevate watches the folder macOS saves screenshots to (the Desktop unless you changed it in ⇧⌘5 → Options), so macOS asks once to let it see that folder. Tip: switch off Show Floating Thumbnail in ⇧⌘5 → Options and screenshots pop up straight away.")
                }

                Section {
                    Picker("Shortcut", selection: Binding(
                        get: { settings.commandShortcut },
                        set: { shortcut in
                            settings.commandShortcut = shortcut
                            CommandHotKey.shared.apply(shortcut)
                        }
                    )) {
                        ForEach(CommandShortcut.allCases) { shortcut in
                            Text(shortcut.label).tag(shortcut)
                        }
                    }
                    CommandStatusRow(hotKey: CommandHotKey.shared, tryIt: SettingsWindowController.shared.openCommand)
                } header: {
                    Text("Elevate Command")
                } footer: {
                    Text("Press the shortcut anywhere to open apps, run Elevate's actions, find an order by its number or customer, do sums like 12*7+3, ask Apple Intelligence, or search the web and ask Claude. fn Space needs Accessibility permission so Elevate can spot those two keys; every other key goes straight through. ⌥ Space and the others need no permission. If the emoji picker opens too, set Keyboard → Press 🌐 key to → Do Nothing.")
                }

                Section {
                    Toggle("Open when my Mac wakes up", isOn: $settings.todoOnWake)
                    Toggle("Remind me in the notch when a to-do is due", isOn: $settings.todoReminders)
                    LabeledContent("To-dos") {
                        HStack(spacing: 10) {
                            Text(TodoStore.shared.count(.today) == 0 ? "Nothing due today" : "\(TodoStore.shared.count(.today)) due today")
                                .foregroundStyle(.secondary)
                            if let openTodo = SettingsWindowController.shared.openTodo {
                                Button("Open To-Do") { openTodo() }
                            }
                        }
                    }
                } header: {
                    Text("To-Do")
                } footer: {
                    Text("Your to-do list opens by itself when you wake or unlock your Mac (not more than once every two minutes), and from the menu bar or Elevate Command (type “todo”). Add things in plain English: “call mum tomorrow 5pm”, “dentist 20 Dec 3:30pm”, “gym every weekday 7am”. Add ! !! or !!! for priority and #name for a list. To-dos with a time pop out of the notch when they're due. Saved on this Mac in Application Support/Elevate.")
                }

                Section {
                    Toggle("Show when headphones connect", isOn: Binding(
                        get: { settings.headphonesPopups },
                        set: { on in
                            settings.headphonesPopups = on
                            if on {
                                SettingsWindowController.shared.headphones?.start()
                            } else {
                                SettingsWindowController.shared.headphones?.stop()
                            }
                        }
                    ))
                    Toggle("Show when they disconnect", isOn: $settings.headphonesDisconnect)
                        .disabled(!settings.headphonesPopups)
                    Toggle("Warn when the battery gets to 20% and 10%", isOn: $settings.headphonesLowBattery)
                        .disabled(!settings.headphonesPopups)
                    HeadphonesPictureRow()
                    Picker("Drawing colour", selection: $settings.headphonesFinish) {
                        ForEach(HeadphonesFinish.allCases) { finish in
                            Text(finish.label).tag(finish)
                        }
                    }
                    HeadphonesStatusRow(
                        service: SettingsWindowController.shared.headphones,
                        test: SettingsWindowController.shared.testHeadphones
                    )
                } header: {
                    Text("Headphones")
                } footer: {
                    Text("When your Bose (or any Bluetooth headphones) connect, the notch drops down like AirPods do on iPhone: your headphones spin in, with their name and a battery ring. For the real thing, click Choose Photo… and pick a picture of your headphones (one you took, or one saved from the maker's website): Elevate cuts out the background on this Mac and keeps it in Application Support/Elevate. The battery shows if your headphones tell macOS it, as in the Bluetooth menu; it can take a few seconds to appear. macOS asks once to let Elevate use Bluetooth.")
                }

                Section {
                    AIStatusRow()
                    Toggle("Ask Apple Intelligence from Elevate Command", isOn: $settings.aiEnabled)
                    Toggle("Work on text I've selected", isOn: $settings.aiUsesSelection)
                        .disabled(!settings.aiEnabled)
                } header: {
                    Text("Apple Intelligence")
                } footer: {
                    Text("Type a question into Elevate Command and press ↩, or select some text in any app first and press fn Space to rewrite, fix, shorten, translate or summarise it; ↩ puts the new text back. It's free and private: Apple's model runs on this Mac, works offline, and nothing is sent anywhere. Your orders, music and tennis picks are only given to it when a question is about them. It's smaller than Claude, so for hard questions use Ask Claude instead. Needs Apple Intelligence switched on in System Settings → Apple Intelligence & Siri.")
                }

                Section {
                    HStack {
                        Text("Elevate \(Self.version)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reset to Defaults") {
                            settings.resetToDefaults()
                            CommandHotKey.shared.apply(settings.commandShortcut)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 500, minHeight: 640)
        .onChange(of: previewState) { _, state in
            withAnimation(preview.viewModel.animation) {
                preview.show(state)
            }
        }
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            // Leave the switch showing the real state below.
        }
        launchAtLogin = service.status == .enabled
    }
}

/// "Ready", or the way to let fn Space work.
struct CommandStatusRow: View {
    @ObservedObject var hotKey: CommandHotKey
    var tryIt: (@MainActor () -> Void)?

    var body: some View {
        LabeledContent("Status") {
            HStack(spacing: 10) {
                Text(hotKey.statusText)
                    .foregroundStyle(isProblem ? Color.orange : Color.secondary)
                    .lineLimit(2)
                if hotKey.state == .needsAccessibility {
                    Button("Open Accessibility Settings") {
                        CommandHotKey.openAccessibilitySettings()
                    }
                } else if hotKey.state == .ready, let tryIt {
                    Button("Try It") { tryIt() }
                }
            }
        }
    }

    private var isProblem: Bool {
        hotKey.state == .needsAccessibility || hotKey.state == .taken
    }
}

/// "Ready, on this Mac", or how to switch Apple Intelligence on.
struct AIStatusRow: View {
    @State private var status = AppleIntelligence.status

    var body: some View {
        LabeledContent("Status") {
            HStack(spacing: 10) {
                Text(AppleIntelligence.statusText)
                    .foregroundStyle(status == .available ? Color.secondary : Color.orange)
                    .lineLimit(2)
                if status == .notEnabled || status == .notReady {
                    Button("Open Settings") { AppleIntelligence.openSettings() }
                    Button("Check Again") { status = AppleIntelligence.status }
                }
            }
        }
        .onAppear { status = AppleIntelligence.status }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = AppleIntelligence.status
        }
    }
}

/// "Watching Desktop", or how to let Elevate see the screenshot folder.
struct ScreenshotStatusRow: View {
    @ObservedObject var shots: ScreenshotService

    var body: some View {
        LabeledContent("Status") {
            HStack(spacing: 10) {
                Text(shots.statusText)
                    .foregroundStyle(isProblem ? Color.orange : Color.secondary)
                    .lineLimit(2)
                if isProblem {
                    Button("Open Privacy Settings") {
                        ScreenshotService.openPrivacySettings()
                    }
                    Button("Try Again") {
                        shots.restart()
                    }
                } else {
                    Button("Open Folder") {
                        shots.openFolder()
                    }
                }
            }
        }
    }

    private var isProblem: Bool {
        switch shots.status {
        case .noAccess, .missingFolder: return true
        default: return false
        }
    }
}

/// "Connected, Tennis TV ran 2h ago" with buttons to check again and open GitHub.
struct TennisStatusRow: View {
    @ObservedObject var tennis: TennisBotService

    var body: some View {
        LabeledContent("Status") {
            HStack(spacing: 10) {
                Text(tennis.statusText)
                    .foregroundStyle(tennis.status == .ready ? Color.secondary : Color.orange)
                    .lineLimit(2)
                Button("Check Now") {
                    tennis.refresh(force: true)
                }
                Button("Open on GitHub") {
                    NSWorkspace.shared.open(TennisBotData.actionsURL)
                }
            }
        }
    }
}

/// Paste, save or remove the GitHub token.
struct TennisTokenRows: View {
    @ObservedObject var tennis: TennisBotService
    @State var token = ""
    @State var message: String?

    var body: some View {
        LabeledContent("GitHub token") {
            HStack(spacing: 8) {
                SecureField("Token", text: $token, prompt: Text(placeholder))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 210)
                    .onSubmit(save)
                Button("Save", action: save)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if tennis.tokenSource == .saved {
                    Button("Remove") {
                        tennis.removeToken()
                        message = "Removed from the Keychain."
                    }
                }
            }
        }
        LabeledContent(message ?? "No token yet?") {
            Button("Create a Token on GitHub…") {
                NSWorkspace.shared.open(TennisBotData.newTokenURL)
            }
        }
    }

    private var placeholder: String {
        switch tennis.tokenSource {
        case .saved: return "Saved in your Keychain"
        case .githubCLI: return "Using the GitHub CLI"
        case nil: return "github_pat_…"
        }
    }

    private func save() {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard GitHubToken.isPlausible(trimmed) else {
            message = "That doesn't look like a GitHub token."
            return
        }
        if tennis.saveToken(trimmed) {
            token = ""
            message = "Saved. Checking GitHub…"
        } else {
            message = "Couldn't save it to the Keychain."
        }
    }
}

/// "12 orders, 4 open" with a button to open OrderTrack.
struct OrderTrackStatusRow: View {
    @ObservedObject var orders: OrderTrackService

    var body: some View {
        LabeledContent("Status") {
            HStack(spacing: 10) {
                Text(orders.statusText)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if orders.isAppInstalled {
                    Button("Open OrderTrack") {
                        OrderTrackService.openApp()
                    }
                }
            }
        }
    }
}
