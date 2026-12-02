import AppKit
import ServiceManagement
import SwiftUI

/// The Customise window, opened from the menu bar icon or the gear in the notch.
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    /// The app's live OrderTrack reader, for the status line.
    var orders: OrderTrackService?
    private var window: NSWindow?

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Customise Elevate"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(liveOrders: orders))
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

    var id: String { rawValue }

    var label: String {
        switch self {
        case .open: return "Open"
        case .music: return "Music"
        case .song: return "New song"
        case .charging: return "Charging"
        case .orders: return "Orders"
        case .newOrder: return "New order"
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
    let viewModel: NotchViewModel
    let sampleOrders = SampleOrders.summary()

    init() {
        nowPlaying = NowPlayingService()
        battery = BatteryService()
        orders = OrderTrackService()
        viewModel = NotchViewModel(nowPlaying: nowPlaying, battery: battery, orders: orders)
        viewModel.notchSize = CGSize(width: 185, height: 32)
        battery.setPreview(percent: 82, charging: true)
        nowPlaying.setPreview(track: SampleMusic.track(), artwork: SampleMusic.artwork())
        orders.setPreview(sampleOrders)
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
    var liveOrders: OrderTrackService?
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
                .pickerStyle(.segmented)
                .labelsHidden()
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

                Section("Music") {
                    Toggle("Show music beside the camera", isOn: $settings.showCompactMusic)
                    Toggle("Pop up when the song changes", isOn: $settings.songChangePopup)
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
                    HStack {
                        Text("Elevate \(Self.version)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reset to Defaults") {
                            settings.resetToDefaults()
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
