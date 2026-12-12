import AppKit
import SwiftUI

enum AccentSource: String, CaseIterable, Identifiable {
    case album
    case custom

    var id: String { rawValue }
}

enum VisualizerStyle: String, CaseIterable, Identifiable {
    case bars
    case wave
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bars: return "Bars"
        case .wave: return "Wave"
        case .off: return "Off"
        }
    }
}

enum NotchScale: String, CaseIterable, Identifiable {
    case small
    case standard
    case large

    var id: String { rawValue }

    var label: String {
        switch self {
        case .small: return "Small"
        case .standard: return "Standard"
        case .large: return "Large"
        }
    }

    var factor: CGFloat {
        switch self {
        case .small: return 0.9
        case .standard: return 1
        case .large: return 1.15
        }
    }
}

/// Everything you can customise, saved in UserDefaults. Views observe it, so
/// changes show up in the notch straight away.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Key {
        static let accentSource = "accentSource"
        static let customAccent = "customAccent"
        static let visualizer = "visualizer"
        static let size = "notchScale"
        static let roundness = "roundness"
        static let albumGlow = "albumGlow"
        static let headerLabel = "headerLabel"
        static let showClock = "showClock"
        static let use24HourClock = "use24HourClock"
        static let showBatteryInHeader = "showBatteryInHeader"
        static let animationSpeed = "animationSpeed"
        static let showCompactMusic = "showCompactMusic"
        static let songChangePopup = "songChangePopup"
        static let lyricsEnabled = "lyricsEnabled"
        static let lyricsUnderNotch = "lyricsUnderNotch"
        static let lyricsInOpenNotch = "lyricsInOpenNotch"
        static let openOnHover = "openOnHover"
        static let hoverDelay = "hoverDelay"
        static let haptics = "haptics"
        static let quitOtherNotchApps = "quitOtherNotchApps"
        static let chargingAlerts = "chargingAlerts"
        static let lowBatteryAlerts = "lowBatteryAlerts"
        static let ordersEnabled = "ordersEnabled"
        static let newOrderPopups = "newOrderPopups"
        static let orderReminders = "orderReminders"
        static let hideMoney = "hideMoney"
        static let tennisEnabled = "tennisEnabled"
        static let tennisPicksPopups = "tennisPicksPopups"
        static let tennisFailurePopups = "tennisFailurePopups"
        static let screenshotsEnabled = "screenshotsEnabled"
        static let screenshotsTab = "screenshotsTab"
        static let commandShortcut = "commandShortcut"
        static let aiEnabled = "aiEnabled"
        static let aiUsesSelection = "aiUsesSelection"
        static let todoOnWake = "todoOnWake"
        static let todoReminders = "todoReminders"
        static let headphonesPopups = "headphonesPopups"
        static let headphonesDisconnect = "headphonesDisconnect"
        static let headphonesLowBattery = "headphonesLowBattery"
        static let headphonesFinish = "headphonesFinish"
        static let headphonesUsePhoto = "headphonesUsePhoto"
    }

    private var defaults: UserDefaults { .standard }

    // MARK: Look

    @Published var accentSource: AccentSource { didSet { defaults.set(accentSource.rawValue, forKey: Key.accentSource) } }
    @Published var customAccent: Color { didSet { defaults.set(Self.hex(from: customAccent), forKey: Key.customAccent) } }
    @Published var visualizer: VisualizerStyle { didSet { defaults.set(visualizer.rawValue, forKey: Key.visualizer) } }
    @Published var size: NotchScale { didSet { defaults.set(size.rawValue, forKey: Key.size) } }
    /// Bottom corner radius of the open notch.
    @Published var roundness: Double { didSet { defaults.set(roundness, forKey: Key.roundness) } }
    @Published var albumGlow: Bool { didSet { defaults.set(albumGlow, forKey: Key.albumGlow) } }
    /// Shown top left of the open notch when Spotify isn't open.
    @Published var headerLabel: String { didSet { defaults.set(headerLabel, forKey: Key.headerLabel) } }
    @Published var showClock: Bool { didSet { defaults.set(showClock, forKey: Key.showClock) } }
    @Published var use24HourClock: Bool { didSet { defaults.set(use24HourClock, forKey: Key.use24HourClock) } }
    @Published var showBatteryInHeader: Bool { didSet { defaults.set(showBatteryInHeader, forKey: Key.showBatteryInHeader) } }
    @Published var animationSpeed: Double { didSet { defaults.set(animationSpeed, forKey: Key.animationSpeed) } }

    // MARK: Music

    @Published var showCompactMusic: Bool { didSet { defaults.set(showCompactMusic, forKey: Key.showCompactMusic) } }
    @Published var songChangePopup: Bool { didSet { defaults.set(songChangePopup, forKey: Key.songChangePopup) } }
    /// Synced lyrics from LRCLIB.
    @Published var lyricsEnabled: Bool { didSet { defaults.set(lyricsEnabled, forKey: Key.lyricsEnabled) } }
    /// The line being sung, just under the closed notch.
    @Published var lyricsUnderNotch: Bool { didSet { defaults.set(lyricsUnderNotch, forKey: Key.lyricsUnderNotch) } }
    /// Scrolling lyrics in place of the clock in the open notch.
    @Published var lyricsInOpenNotch: Bool { didSet { defaults.set(lyricsInOpenNotch, forKey: Key.lyricsInOpenNotch) } }

    // MARK: Behaviour

    @Published var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: Key.openOnHover) } }
    /// Seconds the pointer must rest on the notch before it opens.
    @Published var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Key.hoverDelay) } }
    @Published var haptics: Bool { didSet { defaults.set(haptics, forKey: Key.haptics) } }
    /// Quit boring.notch, Atoll and other notch apps so only Elevate uses the notch.
    @Published var quitOtherNotchApps: Bool { didSet { defaults.set(quitOtherNotchApps, forKey: Key.quitOtherNotchApps) } }

    // MARK: Alerts

    @Published var chargingAlerts: Bool { didSet { defaults.set(chargingAlerts, forKey: Key.chargingAlerts) } }
    @Published var lowBatteryAlerts: Bool { didSet { defaults.set(lowBatteryAlerts, forKey: Key.lowBatteryAlerts) } }

    // MARK: OrderTrack

    /// The Orders tab in the open notch.
    @Published var ordersEnabled: Bool { didSet { defaults.set(ordersEnabled, forKey: Key.ordersEnabled) } }
    @Published var newOrderPopups: Bool { didSet { defaults.set(newOrderPopups, forKey: Key.newOrderPopups) } }
    /// Once a day for each overdue or due-today order or payment.
    @Published var orderReminders: Bool { didSet { defaults.set(orderReminders, forKey: Key.orderReminders) } }
    /// Shows dots instead of prices and totals, for screen sharing.
    @Published var hideMoney: Bool { didSet { defaults.set(hideMoney, forKey: Key.hideMoney) } }

    // MARK: Tennis bot

    /// The Tennis tab in the open notch.
    @Published var tennisEnabled: Bool { didSet { defaults.set(tennisEnabled, forKey: Key.tennisEnabled) } }
    @Published var tennisPicksPopups: Bool { didSet { defaults.set(tennisPicksPopups, forKey: Key.tennisPicksPopups) } }
    /// When a bot that was working starts failing.
    @Published var tennisFailurePopups: Bool { didSet { defaults.set(tennisFailurePopups, forKey: Key.tennisFailurePopups) } }

    // MARK: Screenshots

    /// New screenshots pop up in the notch, ready to drag into a chat.
    @Published var screenshotsEnabled: Bool { didSet { defaults.set(screenshotsEnabled, forKey: Key.screenshotsEnabled) } }
    /// The Screenshots tab with the last few.
    @Published var screenshotsTab: Bool { didSet { defaults.set(screenshotsTab, forKey: Key.screenshotsTab) } }

    // MARK: Elevate Command

    /// The keys that open Elevate Command, from anywhere.
    @Published var commandShortcut: CommandShortcut { didSet { defaults.set(commandShortcut.rawValue, forKey: Key.commandShortcut) } }

    // MARK: Apple Intelligence

    /// Ask, rewrite and explain in Elevate Command, on this Mac.
    @Published var aiEnabled: Bool { didSet { defaults.set(aiEnabled, forKey: Key.aiEnabled) } }
    /// Offer Rewrite, Fix, Summarise and so on for text selected in other apps.
    @Published var aiUsesSelection: Bool { didSet { defaults.set(aiUsesSelection, forKey: Key.aiUsesSelection) } }

    // MARK: To-Do

    /// Open the To-Do panel when the Mac wakes or is unlocked.
    @Published var todoOnWake: Bool { didSet { defaults.set(todoOnWake, forKey: Key.todoOnWake) } }
    /// Pop up in the notch when a to-do with a time is due.
    @Published var todoReminders: Bool { didSet { defaults.set(todoReminders, forKey: Key.todoReminders) } }

    // MARK: Headphones

    /// The AirPods-style card when Bluetooth headphones connect.
    @Published var headphonesPopups: Bool { didSet { defaults.set(headphonesPopups, forKey: Key.headphonesPopups) } }
    /// A short card when they disconnect.
    @Published var headphonesDisconnect: Bool { didSet { defaults.set(headphonesDisconnect, forKey: Key.headphonesDisconnect) } }
    /// A card when their battery reaches 20% and 10%.
    @Published var headphonesLowBattery: Bool { didSet { defaults.set(headphonesLowBattery, forKey: Key.headphonesLowBattery) } }
    /// The colour the headphones are drawn in.
    @Published var headphonesFinish: HeadphonesFinish { didSet { defaults.set(headphonesFinish.rawValue, forKey: Key.headphonesFinish) } }
    /// Show your own photo (Customise → Choose Photo) instead of the drawing.
    @Published var headphonesUsePhoto: Bool { didSet { defaults.set(headphonesUsePhoto, forKey: Key.headphonesUsePhoto) } }

    static let defaultAccent = Color(red: 0.55, green: 0.45, blue: 1.0)

    private init() {
        let d = UserDefaults.standard
        accentSource = AccentSource(rawValue: d.string(forKey: Key.accentSource) ?? "") ?? .album
        customAccent = d.string(forKey: Key.customAccent).flatMap(Self.color(fromHex:)) ?? Self.defaultAccent
        visualizer = VisualizerStyle(rawValue: d.string(forKey: Key.visualizer) ?? "") ?? .bars
        size = NotchScale(rawValue: d.string(forKey: Key.size) ?? "") ?? .standard
        roundness = d.object(forKey: Key.roundness) as? Double ?? 32
        albumGlow = d.object(forKey: Key.albumGlow) as? Bool ?? true
        headerLabel = d.string(forKey: Key.headerLabel) ?? "Elevate"
        showClock = d.object(forKey: Key.showClock) as? Bool ?? true
        use24HourClock = d.object(forKey: Key.use24HourClock) as? Bool ?? false
        showBatteryInHeader = d.object(forKey: Key.showBatteryInHeader) as? Bool ?? true
        animationSpeed = d.object(forKey: Key.animationSpeed) as? Double ?? 1
        showCompactMusic = d.object(forKey: Key.showCompactMusic) as? Bool ?? true
        songChangePopup = d.object(forKey: Key.songChangePopup) as? Bool ?? true
        lyricsEnabled = d.object(forKey: Key.lyricsEnabled) as? Bool ?? true
        lyricsUnderNotch = d.object(forKey: Key.lyricsUnderNotch) as? Bool ?? true
        lyricsInOpenNotch = d.object(forKey: Key.lyricsInOpenNotch) as? Bool ?? true
        openOnHover = d.object(forKey: Key.openOnHover) as? Bool ?? true
        hoverDelay = d.object(forKey: Key.hoverDelay) as? Double ?? 0.25
        haptics = d.object(forKey: Key.haptics) as? Bool ?? true
        quitOtherNotchApps = d.object(forKey: Key.quitOtherNotchApps) as? Bool ?? true
        chargingAlerts = d.object(forKey: Key.chargingAlerts) as? Bool ?? true
        lowBatteryAlerts = d.object(forKey: Key.lowBatteryAlerts) as? Bool ?? true
        ordersEnabled = d.object(forKey: Key.ordersEnabled) as? Bool ?? true
        newOrderPopups = d.object(forKey: Key.newOrderPopups) as? Bool ?? true
        orderReminders = d.object(forKey: Key.orderReminders) as? Bool ?? true
        hideMoney = d.object(forKey: Key.hideMoney) as? Bool ?? false
        tennisEnabled = d.object(forKey: Key.tennisEnabled) as? Bool ?? true
        tennisPicksPopups = d.object(forKey: Key.tennisPicksPopups) as? Bool ?? true
        tennisFailurePopups = d.object(forKey: Key.tennisFailurePopups) as? Bool ?? true
        screenshotsEnabled = d.object(forKey: Key.screenshotsEnabled) as? Bool ?? true
        screenshotsTab = d.object(forKey: Key.screenshotsTab) as? Bool ?? true
        commandShortcut = CommandShortcut(rawValue: d.string(forKey: Key.commandShortcut) ?? "") ?? .fnSpace
        aiEnabled = d.object(forKey: Key.aiEnabled) as? Bool ?? true
        aiUsesSelection = d.object(forKey: Key.aiUsesSelection) as? Bool ?? true
        todoOnWake = d.object(forKey: Key.todoOnWake) as? Bool ?? true
        todoReminders = d.object(forKey: Key.todoReminders) as? Bool ?? true
        headphonesPopups = d.object(forKey: Key.headphonesPopups) as? Bool ?? true
        headphonesDisconnect = d.object(forKey: Key.headphonesDisconnect) as? Bool ?? true
        headphonesLowBattery = d.object(forKey: Key.headphonesLowBattery) as? Bool ?? true
        headphonesFinish = HeadphonesFinish(rawValue: d.string(forKey: Key.headphonesFinish) ?? "") ?? .black
        headphonesUsePhoto = d.object(forKey: Key.headphonesUsePhoto) as? Bool ?? true
    }

    func resetToDefaults() {
        accentSource = .album
        customAccent = Self.defaultAccent
        visualizer = .bars
        size = .standard
        roundness = 32
        albumGlow = true
        headerLabel = "Elevate"
        showClock = true
        use24HourClock = false
        showBatteryInHeader = true
        animationSpeed = 1
        showCompactMusic = true
        songChangePopup = true
        lyricsEnabled = true
        lyricsUnderNotch = true
        lyricsInOpenNotch = true
        openOnHover = true
        hoverDelay = 0.25
        haptics = true
        quitOtherNotchApps = true
        chargingAlerts = true
        lowBatteryAlerts = true
        ordersEnabled = true
        newOrderPopups = true
        orderReminders = true
        hideMoney = false
        tennisEnabled = true
        tennisPicksPopups = true
        tennisFailurePopups = true
        screenshotsEnabled = true
        screenshotsTab = true
        commandShortcut = .fnSpace
        aiEnabled = true
        aiUsesSelection = true
        todoOnWake = true
        todoReminders = true
        headphonesPopups = true
        headphonesDisconnect = true
        headphonesLowBattery = true
        headphonesFinish = .black
        headphonesUsePhoto = true
    }

    /// A price or total, or dots when money is hidden.
    func money(_ value: Double, short: Bool = false) -> String {
        if hideMoney { return "£••" }
        return short ? OrderTrackData.shortMoney(value) : OrderTrackData.money(value)
    }

    /// The colour used for bars, progress and glow.
    func accent(album: NSColor) -> Color {
        accentSource == .custom ? customAccent : Color(nsColor: album)
    }

    // MARK: Colour storage

    static func hex(from color: Color) -> String {
        let rgb = NSColor(color).usingColorSpace(.sRGB) ?? .white
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
    }

    static func color(fromHex hex: String) -> Color? {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        return Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

enum Haptics {
    @MainActor
    static func tap() {
        guard AppSettings.shared.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

/// Runs `body` on the main actor, in the order calls were made, from any thread.
func onMain(_ body: @escaping @MainActor () -> Void) {
    DispatchQueue.main.async {
        MainActor.assumeIsolated(body)
    }
}
