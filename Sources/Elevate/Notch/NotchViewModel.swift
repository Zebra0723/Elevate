import AppKit
import SwiftUI

/// What the notch is showing. Exactly one at a time, picked by `NotchViewModel.mode`.
enum NotchMode: Equatable {
    /// Same size as the camera housing, so it is invisible.
    case idle
    /// The pointer is on the notch: it swells a little.
    case peek
    /// A live activity (music) widens the notch sideways.
    case compact
    /// A short pop-up such as "Charging".
    case alert
    /// Dropped down into the full panel.
    case expanded
}

enum NotchAlert: Equatable {
    case pluggedIn(percent: Int)
    case unplugged(percent: Int)
    case fullyCharged
    case lowBattery(percent: Int)
    /// A new song started: shows its title under the camera for a moment.
    case nowPlaying(title: String, artist: String)
    /// OrderTrack saved a new order (count > 1 when several came in at once).
    case newOrder(OrderInfo, count: Int)
    /// Something is overdue or due today; `more` is how many others are.
    case orderReminder(OrderAttention, more: Int)
    /// TennisTVBot submitted picks for a competition.
    case tennisPicks(TennisPicks)
    /// One of TennisTVBot's bots was working and has now failed.
    case tennisFailure(TennisBotRun)
    /// A screenshot was just taken.
    case screenshot(ScreenshotItem)
    /// A to-do with a time is due.
    case todo(TodoAlert)
    /// Headphones connected, disconnected or running low.
    case headphones(HeadphonesAlert)

    var isNowPlaying: Bool {
        if case .nowPlaying = self { return true }
        return false
    }

    var isOrder: Bool {
        switch self {
        case .newOrder, .orderReminder: return true
        default: return false
        }
    }

    var isTennis: Bool {
        switch self {
        case .tennisPicks, .tennisFailure: return true
        default: return false
        }
    }

    var isScreenshot: Bool {
        if case .screenshot = self { return true }
        return false
    }

    var isTodo: Bool {
        if case .todo = self { return true }
        return false
    }

    var isHeadphones: Bool {
        if case .headphones = self { return true }
        return false
    }

    /// A card with an icon and two lines of text (orders, tennis, screenshots, to-dos).
    var isCard: Bool { isOrder || isTennis || isScreenshot || isTodo }

    /// Drops below the camera with a line of text, rather than staying level with it.
    var isTall: Bool { isNowPlaying || isCard || isHeadphones }
}

/// The pages of the open notch.
enum NotchTab: String, CaseIterable {
    case home
    case orders
    case tennis
    case screenshots
}

@MainActor
final class NotchViewModel: ObservableObject {
    let nowPlaying: NowPlayingService
    let battery: BatteryService
    let orders: OrderTrackService
    let tennis: TennisBotService
    let lyrics: LyricsService
    let screenshots: ScreenshotService

    /// Size of the hardware notch, or of the stand-in on screens without one.
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var hasPhysicalNotch = true

    @Published private(set) var isHovering = false
    @Published private(set) var isExpanded = false
    @Published private(set) var alert: NotchAlert?
    @Published private(set) var musicActive = false
    /// The playing song has synced lyrics.
    @Published private(set) var hasLyrics = false
    /// The page picked in the open notch; see `activeTab`.
    @Published var tab: NotchTab = .home

    private var settings: AppSettings { .shared }
    /// Opens the To-Do panel, for a tap on a to-do reminder.
    var onOpenTodo: (@MainActor () -> Void)?

    private var hoverTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var musicIdleTask: Task<Void, Never>?

    init(
        nowPlaying: NowPlayingService,
        battery: BatteryService,
        orders: OrderTrackService,
        tennis: TennisBotService,
        lyrics: LyricsService,
        screenshots: ScreenshotService
    ) {
        self.nowPlaying = nowPlaying
        self.battery = battery
        self.orders = orders
        self.tennis = tennis
        self.lyrics = lyrics
        self.screenshots = screenshots
        hasLyrics = lyrics.hasSyncedLyrics
        screenshots.onNewScreenshot = { [weak self] item in
            self?.newScreenshot(item)
        }
        lyrics.onAvailabilityChange = { [weak self] in
            guard let self else { return }
            self.hasLyrics = self.lyrics.hasSyncedLyrics
        }
        nowPlaying.onTrackChange = { [weak self] old, new in
            self?.trackChanged(old: old, new: new)
        }
        battery.onEvent = { [weak self] event in
            self?.batteryEvent(event)
        }
        orders.onNewOrders = { [weak self] fresh in
            self?.newOrders(fresh)
        }
        orders.onReminders = { [weak self] items in
            self?.remind(items) ?? false
        }
        tennis.onNewPicks = { [weak self] picks in
            self?.newPicks(picks)
        }
        tennis.onFailure = { [weak self] run in
            self?.botFailed(run)
        }
    }

    // MARK: - State

    var mode: NotchMode {
        if isExpanded { return .expanded }
        if alert != nil { return .alert }
        if musicActive && settings.showCompactMusic { return .compact }
        if isHovering { return .peek }
        return .idle
    }

    /// The page shown when open: Home if the picked tab is turned off.
    var activeTab: NotchTab {
        isTabEnabled(tab) ? tab : .home
    }

    /// The tabs to offer, in order. Just Home means no tab switch at all.
    var tabs: [NotchTab] {
        NotchTab.allCases.filter(isTabEnabled)
    }

    func isTabEnabled(_ tab: NotchTab) -> Bool {
        switch tab {
        case .home: return true
        case .orders: return settings.ordersEnabled
        case .tennis: return settings.tennisEnabled
        case .screenshots: return settings.screenshotsEnabled && settings.screenshotsTab
        }
    }

    /// The line being sung shows under the closed notch while music plays.
    var showsLyricStrip: Bool {
        hasLyrics && settings.lyricsEnabled && settings.lyricsUnderNotch
    }

    /// Scrolling lyrics take the clock's place in the open notch.
    var showsLyricsColumn: Bool {
        hasLyrics && settings.lyricsEnabled && settings.lyricsInOpenNotch && nowPlaying.track != nil
    }

    var lyricStripHeight: CGFloat { 22 }

    /// On screens without a notch there is nothing to cover when idle.
    var isShapeVisible: Bool {
        hasPhysicalNotch || mode != .idle
    }

    // MARK: - Geometry

    /// Size of the black body, not counting the outward curves at the top.
    var bodySize: CGSize {
        let notch = notchSize
        switch mode {
        case .idle:
            return notch
        case .peek:
            return CGSize(width: notch.width + 18, height: notch.height + 6)
        case .compact:
            if showsLyricStrip {
                let width = max(notch.width + 2 * 86, 350)
                let height = notch.height + lyricStripHeight
                return isHovering ? CGSize(width: width + 14, height: height + 4) : CGSize(width: width, height: height)
            }
            let width = notch.width + 2 * compactSideWidth
            return isHovering
                ? CGSize(width: width + 14, height: notch.height + 4)
                : CGSize(width: width, height: notch.height)
        case .alert:
            if alert?.isHeadphones == true {
                return CGSize(width: max(notch.width + 2 * 124, 430), height: notch.height + 86)
            }
            if alert?.isCard == true {
                return CGSize(width: max(notch.width + 2 * 112, 410), height: notch.height + 42)
            }
            if alert?.isNowPlaying == true {
                return CGSize(width: max(notch.width + 2 * 84, 350), height: notch.height + 42)
            }
            return CGSize(width: notch.width + 2 * alertSideWidth, height: notch.height)
        case .expanded:
            let scale = settings.size.factor
            return CGSize(width: max(notch.width + 2 * 180, 560) * scale, height: notch.height + 158 * scale)
        }
    }

    var compactSideWidth: CGFloat { notchSize.height + 12 }
    var alertSideWidth: CGFloat { 112 }

    var topRadius: CGFloat {
        switch mode {
        case .idle: return 0
        case .expanded: return 14
        default: return 8
        }
    }

    var bottomRadius: CGFloat {
        switch mode {
        case .idle: return 10
        case .peek: return 13
        case .compact: return showsLyricStrip ? 18 : 13
        case .alert:
            if alert?.isHeadphones == true { return 30 }
            return alert?.isTall == true ? 22 : 13
        case .expanded: return CGFloat(settings.roundness)
        }
    }

    /// Opening bounces a little; everything else settles quickly.
    var animation: Animation {
        let spring: Animation
        switch mode {
        case .expanded: spring = .spring(response: 0.46, dampingFraction: 0.72)
        case .alert, .compact: spring = .spring(response: 0.42, dampingFraction: 0.76)
        case .idle, .peek: spring = .spring(response: 0.34, dampingFraction: 0.88)
        }
        return spring.speed(settings.animationSpeed)
    }

    // MARK: - Interaction

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        hoverTask?.cancel()

        if hovering {
            guard settings.openOnHover, !isExpanded, NSEvent.pressedMouseButtons == 0 else { return }
            let delay = settings.hoverDelay
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                guard let self, !Task.isCancelled, self.isHovering else { return }
                self.open()
            }
        } else if isExpanded {
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, !Task.isCancelled, !self.isHovering else { return }
                // Don't snap shut in the middle of dragging the progress bar.
                if NSEvent.pressedMouseButtons != 0 {
                    while NSEvent.pressedMouseButtons != 0, !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    guard !Task.isCancelled, !self.isHovering else { return }
                }
                self.close()
            }
        }
    }

    func handleTap() {
        guard !isExpanded else { return }
        // The headphones card just goes away, like on iPhone.
        if alert?.isHeadphones == true {
            alertTask?.cancel()
            alert = nil
            return
        }
        if alert?.isTodo == true {
            alertTask?.cancel()
            alert = nil
            onOpenTodo?()
            return
        }
        // Tapping an order or tennis pop-up opens straight to its tab.
        if alert?.isOrder == true, settings.ordersEnabled {
            tab = .orders
        } else if alert?.isTennis == true, settings.tennisEnabled {
            tab = .tennis
        } else if alert?.isScreenshot == true, isTabEnabled(.screenshots) {
            tab = .screenshots
        }
        open()
    }

    func open(to tab: NotchTab) {
        self.tab = tab
        open()
    }

    func open() {
        guard !isExpanded else { return }
        hoverTask?.cancel()
        alertTask?.cancel()
        alert = nil
        isExpanded = true
        if activeTab == .tennis { tennis.refreshIfStale() }
        Haptics.tap()
    }

    func close() {
        isExpanded = false
    }

    // MARK: - Activities

    func show(_ newAlert: NotchAlert, for seconds: Double = 2.6) {
        guard !isExpanded else { return }
        alert = newAlert
        alertTask?.cancel()
        alertTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
            guard let self, !Task.isCancelled else { return }
            self.alert = nil
        }
    }

    private func trackChanged(old: NowPlayingTrack?, new track: NowPlayingTrack?) {
        musicIdleTask?.cancel()
        if let track, track.isPlaying {
            musicActive = true
            // A different song (not just play after pause): show what it is.
            if track.identity != old?.identity, settings.songChangePopup {
                show(.nowPlaying(title: track.title, artist: track.artist), for: 3.2)
            }
        } else if musicActive {
            // Keep the activity around briefly after pausing, like iPhone does.
            musicIdleTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(6))
                guard let self, !Task.isCancelled else { return }
                if self.nowPlaying.track?.isPlaying != true {
                    self.musicActive = false
                }
            }
        }
    }

    private func newOrders(_ fresh: [OrderInfo]) {
        guard settings.ordersEnabled, settings.newOrderPopups, let latest = fresh.first else { return }
        show(.newOrder(latest, count: fresh.count), for: 5)
        Haptics.tap()
    }

    /// Returns false to be asked again later, while something else is showing.
    private func remind(_ items: [OrderAttention]) -> Bool {
        guard settings.ordersEnabled, settings.orderReminders else { return true }
        guard !isExpanded, alert == nil, let first = items.first else { return false }
        show(.orderReminder(first, more: items.count - 1), for: 5)
        return true
    }

    /// A to-do with a time has come due: pops up even over the open notch.
    func remind(todo item: TodoItem, more: Int) {
        guard settings.todoReminders else { return }
        if isExpanded { close() }
        var parts: [String] = []
        if let due = item.due { parts.append("Due " + TodoDates.time(due)) }
        if more > 0 { parts.append("and \(more) more") }
        parts.append("click to open")
        show(.todo(TodoAlert(
            id: item.id,
            title: item.title,
            subtitle: parts.joined(separator: " · "),
            more: more,
            symbol: more > 0 ? "bell.badge.fill" : "bell.fill",
            colour: item.priority == .high ? TodoPalette.late : Color(red: 1.0, green: 0.62, blue: 0.16)
        )), for: 9)
        Haptics.tap()
    }

    /// "Added: Buy milk", after adding a to-do from Elevate Command.
    func confirm(todo item: TodoItem) {
        guard !isExpanded else { return }
        let when = item.due.map { TodoDates.label($0, hasTime: item.hasTime) } ?? "Anytime"
        show(.todo(TodoAlert(
            id: item.id,
            title: "Added: \(item.title)",
            subtitle: "\(when) · click to see your to-dos",
            more: 0,
            symbol: "checkmark",
            colour: TodoPalette.done
        )), for: 3)
    }

    // MARK: - Headphones

    /// Headphones just connected: the AirPods-style card.
    func headphonesConnected(_ device: HeadphonesDevice) {
        guard settings.headphonesPopups else { return }
        if isExpanded { close() }
        show(.headphones(HeadphonesAlert(
            address: device.address,
            name: device.name,
            battery: device.battery,
            kind: .connected
        )), for: 5)
        Haptics.tap()
    }

    /// The battery was read after connecting: fills the ring in on the card.
    func headphonesBattery(_ device: HeadphonesDevice) {
        guard case .headphones(var info)? = alert, info.address == device.address else { return }
        info.battery = device.battery
        let updated = NotchAlert.headphones(info)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            alert = updated
        }
    }

    func headphonesDisconnected(_ device: HeadphonesDevice) {
        guard settings.headphonesPopups, settings.headphonesDisconnect, !isExpanded else { return }
        show(.headphones(HeadphonesAlert(
            address: device.address,
            name: device.name,
            battery: nil,
            kind: .disconnected
        )), for: 2.8)
    }

    func headphonesLow(_ device: HeadphonesDevice) {
        guard settings.headphonesPopups, settings.headphonesLowBattery else { return }
        if isExpanded { close() }
        show(.headphones(HeadphonesAlert(
            address: device.address,
            name: device.name,
            battery: device.battery,
            kind: .lowBattery
        )), for: 5)
        Haptics.tap()
    }

    /// For the Test button: the real headphones if some are connected.
    func testHeadphones(_ device: HeadphonesDevice?) {
        if isExpanded { close() }
        let device = device ?? HeadphonesDevice(address: "test", name: "Bose QC Headphones", battery: 80)
        show(.headphones(HeadphonesAlert(
            address: device.address,
            name: device.name,
            battery: device.battery,
            kind: .connected
        )), for: 5)
        Haptics.tap()
    }

    private func newPicks(_ picks: TennisPicks) {
        guard settings.tennisEnabled, settings.tennisPicksPopups else { return }
        show(.tennisPicks(picks), for: 5)
    }

    private func newScreenshot(_ item: ScreenshotItem) {
        guard settings.screenshotsEnabled else { return }
        // Already open on the Screenshots tab: it's right there.
        guard !(isExpanded && activeTab == .screenshots) else { return }
        if isExpanded { close() }
        show(.screenshot(item), for: 6)
        Haptics.tap()
    }

    private func botFailed(_ run: TennisBotRun) {
        guard settings.tennisEnabled, settings.tennisFailurePopups else { return }
        show(.tennisFailure(run), for: 5)
    }

    private func batteryEvent(_ event: BatteryEvent) {
        switch event {
        case .pluggedIn(let percent):
            if settings.chargingAlerts { show(.pluggedIn(percent: percent)) }
        case .unplugged(let percent):
            if settings.chargingAlerts { show(.unplugged(percent: percent)) }
        case .fullyCharged:
            if settings.chargingAlerts { show(.fullyCharged) }
        case .low(let percent):
            if settings.lowBatteryAlerts { show(.lowBattery(percent: percent), for: 4) }
        }
    }

    // MARK: - Previews

    /// Puts the notch into a given state for snapshot rendering.
    func applyPreview(
        hovering: Bool = false,
        expanded: Bool = false,
        alert: NotchAlert? = nil,
        music: Bool = false,
        tab: NotchTab = .home
    ) {
        isHovering = hovering
        isExpanded = expanded
        self.alert = alert
        musicActive = music
        self.tab = tab
    }
}
