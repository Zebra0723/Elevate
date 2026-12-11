import AppKit
import SwiftUI

/// What Elevate Command shows for what's typed: apps, Elevate's own actions,
/// your orders, sums, and a web search or Claude to fall back on.
@MainActor
final class CommandModel: ObservableObject {
    @Published var query = "" {
        didSet { if query != oldValue { update() } }
    }
    @Published private(set) var results: [CommandItem] = [] {
        didSet { if results.count != oldValue.count { onLayoutChange?() } }
    }
    @Published var selection = 0
    /// Bumped each time the panel opens, to put the cursor in the field.
    @Published private(set) var focusToken = 0
    /// Where the pointer was last seen, so a row is only picked by hovering
    /// when the mouse really moves, not when rows slide under a still pointer.
    var lastPointer: CGPoint = .zero

    /// Asks the panel to close.
    var onClose: (@MainActor () -> Void)?
    /// The rows or the answer view came or went, so the panel can fit them.
    var onLayoutChange: (@MainActor () -> Void)?

    static let maxRows = 8

    // MARK: Apple Intelligence (see CommandModel+AI.swift)

    /// The questions and answers in the answer view; empty when searching.
    @Published var exchanges: [AIExchange] = [] {
        didSet { if exchanges.isEmpty != oldValue.isEmpty { onLayoutChange?() } }
    }
    @Published var answering = false
    /// The text selected in the app in front when fn Space was pressed.
    @Published var selectedText: SelectedText? {
        didSet { if (selectedText == nil) != (oldValue == nil) { onLayoutChange?() } }
    }
    var chat: AIChat?
    var warmChat: AIChat?
    var aiTask: Task<Void, Never>?
    /// The selection an answer can go in place of.
    var replaceTarget: SelectedText?
    /// Whether ↩ (rather than ⌘↩) puts the answer in place of the selection.
    var answerReplaces = false
    var queryBeforeAnswer = ""
    var exchangeCounter = 0

    let notch: NotchViewModel
    let settings = AppSettings.shared
    private var apps: [AppIndex.App] = []
    private var appsScannedAt: Date?
    private var scanning = false
    private var iconCache: [URL: NSImage] = [:]

    private static let usageKey = "commandUsage"

    init(notch: NotchViewModel) {
        self.notch = notch
    }

    // MARK: - Opening

    /// Fresh and empty each time it opens, with the app list kept current.
    /// `selected` is the text selected in the app in front, if any.
    func prepare(selected: SelectedText? = nil) {
        resetAnswers()
        selectedText = offersAI ? selected : nil
        query = ""
        selection = 0
        lastPointer = NSEvent.mouseLocation
        update()
        refreshApps()
    }

    /// Puts the cursor in the search field.
    func focus() {
        focusToken += 1
    }

    func refreshApps(force: Bool = false) {
        guard !scanning else { return }
        if !force, let appsScannedAt, Date().timeIntervalSince(appsScannedAt) < 300 { return }
        scanning = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let found = AppIndex.scan()
            await self?.appsScanned(found)
        }
    }

    /// For snapshots: the apps right away.
    func loadAppsNow() {
        apps = AppIndex.scan()
        appsScannedAt = Date()
        update()
    }

    private func appsScanned(_ found: [AppIndex.App]) {
        apps = found
        appsScannedAt = Date()
        scanning = false
        update()
    }

    // MARK: - Keys

    func move(_ delta: Int) {
        guard !inAnswerMode, !results.isEmpty else { return }
        selection = (selection + delta + results.count) % results.count
    }

    func runSelected() {
        guard !inAnswerMode, results.indices.contains(selection) else { return }
        run(results[selection])
    }

    func run(_ item: CommandItem) {
        var usage = UserDefaults.standard.dictionary(forKey: Self.usageKey) as? [String: Int] ?? [:]
        if item.kind != .calculator && item.kind != .web {
            usage[item.id, default: 0] += 1
            UserDefaults.standard.set(usage, forKey: Self.usageKey)
        }
        if item.closes { onClose?() }
        item.run()
    }

    func icon(for url: URL) -> NSImage {
        if let cached = iconCache[url] { return cached }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        iconCache[url] = image
        return image
    }

    // MARK: - Results

    func update() {
        guard !inAnswerMode else {
            results = []
            return
        }
        let text = query.trimmingCharacters(in: .whitespaces)
        results = text.isEmpty ? suggestions() : search(text)
        selection = 0
    }

    private func suggestions() -> [CommandItem] {
        // With text selected, it's almost certainly for that.
        if let selectedText, offersAI {
            return Array(textActionItems(selectedText).filter { $0.id != "text.explain" }.prefix(Self.maxRows))
        }
        let usage = UserDefaults.standard.dictionary(forKey: Self.usageKey) as? [String: Int] ?? [:]
        let everything = [todoActionItem()] + actions() + appItems()
        let favourites = everything
            .filter { (usage[$0.id] ?? 0) > 0 }
            .sorted { (usage[$0.id] ?? 0) > (usage[$1.id] ?? 0) }
            .prefix(4)
        let picks = ["action.todo", "action.playPause", "action.orders", "action.runTennis", "action.screenshots", "action.customise"]
        var out = Array(favourites)
        for id in picks where !out.contains(where: { $0.id == id }) {
            if let item = everything.first(where: { $0.id == id }) { out.append(item) }
        }
        return Array(out.prefix(6))
    }

    private func search(_ text: String) -> [CommandItem] {
        let usage = UserDefaults.standard.dictionary(forKey: Self.usageKey) as? [String: Int] ?? [:]
        var matches: [(item: CommandItem, match: Double)] = []
        var pool = [todoActionItem()] + actions() + screenshotItems() + appItems() + orderItems() + todoSearchItems()
        if offersAI { pool += aiActionItems() }
        if offersAI, let selectedText { pool = textActionItems(selectedText) + pool }
        for item in pool {
            let match = Fuzzy.best(text, title: item.title, keywords: item.keywords)
            if match > 0 { matches.append((item, match)) }
        }
        // Loose letters-in-order matches ("saf" in "Sam Okafor") only show
        // when nothing matches properly.
        if matches.contains(where: { $0.match >= Fuzzy.strong }) {
            matches.removeAll { $0.match < Fuzzy.strong }
        }
        var scored: [CommandItem] = matches.map { entry in
            var item = entry.item
            item.score = entry.match + Double(min(usage[item.id] ?? 0, 10)) * 1.5
                - (item.kind == .order ? 6 : 0) - (item.kind == .todo ? 4 : 0)
            return item
        }
        scored.sort { $0.score > $1.score }

        var out: [CommandItem] = []
        if let value = Calculator.evaluate(text) {
            out.append(calculatorItem(value))
        }
        // "todo buy milk", or anything with a day or time in it.
        let todo = selectedText == nil ? todoAddItem(text) : nil
        if let todo, todo.first { out.append(todo.item) }
        // Apple Intelligence goes first for questions and for anything typed
        // over selected text, and otherwise just above the web.
        let ask = offersAI ? aiAskItem(text) : nil
        let askFirst = selectedText != nil || Self.looksLikeQuestion(text)
        if let ask, askFirst {
            // Over selected text, a ready-made action that matches ("fix",
            // "shorter") still beats asking in your own words.
            if selectedText != nil {
                out += scored.filter { $0.id.hasPrefix("text.") }.prefix(3)
                scored.removeAll { $0.id.hasPrefix("text.") }
            }
            out.append(ask)
            if AppleIntelligence.isAvailable { prewarm(for: selectedText != nil ? AIPrompts.writer : AIPrompts.assistant) }
        }
        let web = webItems(text)
        let reserved = web.count + (ask != nil && !askFirst ? 1 : 0) + (todo?.first == false ? 1 : 0)
        // At most 4 orders and 3 to-dos, so apps and actions aren't pushed off.
        var orders = 0
        var todos = 0
        for item in scored where out.count < Self.maxRows - reserved {
            if item.kind == .order {
                guard orders < 4 else { continue }
                orders += 1
            }
            if item.kind == .todo {
                guard todos < 3 else { continue }
                todos += 1
            }
            out.append(item)
        }
        if let todo, !todo.first { out.append(todo.item) }
        if let ask, !askFirst { out.append(ask) }
        out.append(contentsOf: web)
        return Array(out.prefix(Self.maxRows))
    }

    // MARK: - Sources

    private func appItems() -> [CommandItem] {
        apps.map { app in
            CommandItem(
                id: "app." + (app.bundleID ?? app.url.path),
                title: app.name,
                subtitle: app.url.deletingLastPathComponent().path,
                icon: .app(app.url),
                kind: .app
            ) {
                NSWorkspace.shared.openApplication(at: app.url, configuration: NSWorkspace.OpenConfiguration())
            }
        }
    }

    private func actions() -> [CommandItem] {
        let notch = self.notch
        let nowPlaying = notch.nowPlaying
        let tennis = notch.tennis
        let shots = notch.screenshots
        let accent = settings.accentSource == .custom ? settings.customAccent : AppSettings.defaultAccent
        let track = nowPlaying.track
        let playing = track?.isPlaying == true
        let song = track.map { [$0.title, $0.artist].filter { !$0.isEmpty }.joined(separator: " · ") }

        var list: [CommandItem] = [
            CommandItem(
                id: "action.playPause",
                title: playing ? "Pause" : "Play",
                subtitle: song ?? "Spotify",
                icon: .symbol(playing ? "pause.fill" : "play.fill", Color(red: 0.11, green: 0.73, blue: 0.33)),
                kind: .action,
                keywords: ["play", "pause", "music", "spotify", "resume"]
            ) { nowPlaying.send(.togglePlayPause) },
            CommandItem(
                id: "action.next",
                title: "Next Song",
                subtitle: "Skip in Spotify",
                icon: .symbol("forward.fill", Color(red: 0.11, green: 0.73, blue: 0.33)),
                kind: .action,
                keywords: ["skip", "next", "music"]
            ) { nowPlaying.send(.next) },
            CommandItem(
                id: "action.previous",
                title: "Previous Song",
                subtitle: "Back in Spotify",
                icon: .symbol("backward.fill", Color(red: 0.11, green: 0.73, blue: 0.33)),
                kind: .action,
                keywords: ["back", "previous", "restart", "music"]
            ) { nowPlaying.send(.previous) },
            CommandItem(
                id: "action.notch",
                title: "Open the Notch",
                subtitle: "Music, clock and your tabs",
                icon: .symbol("capsule.fill", accent),
                kind: .action,
                keywords: ["notch", "elevate", "island"]
            ) { notch.open() },
            CommandItem(
                id: "action.customise",
                title: "Customise Elevate",
                subtitle: "Look, music, tabs and shortcuts",
                icon: .symbol("slider.horizontal.3", accent),
                kind: .action,
                keywords: ["settings", "preferences", "customize", "options"]
            ) { SettingsWindowController.shared.show() },
            CommandItem(
                id: "action.sleepDisplay",
                title: "Sleep Display",
                subtitle: "Turn the screen off now",
                icon: .symbol("moon.zzz.fill", Color(red: 0.45, green: 0.5, blue: 1.0)),
                kind: .action,
                keywords: ["sleep", "screen off", "display", "lock"]
            ) { CommandModel.runTool("/usr/bin/pmset", ["displaysleepnow"]) },
            CommandItem(
                id: "action.darkMode",
                title: "Toggle Dark Mode",
                subtitle: "Switch between light and dark",
                icon: .symbol("circle.lefthalf.filled", Color.white.opacity(0.85)),
                kind: .action,
                keywords: ["dark", "light", "appearance", "theme"]
            ) { CommandModel.toggleDarkMode() },
        ]

        if settings.ordersEnabled {
            list.append(CommandItem(
                id: "action.orders",
                title: "Orders",
                subtitle: notch.orders.statusText,
                icon: .symbol("shippingbox.fill", OrdersPalette.chameleon),
                kind: .action,
                keywords: ["orders", "ordertrack", "chameleon", "hackulator", "sales"]
            ) { notch.open(to: .orders) })
        }
        if settings.tennisEnabled {
            list.append(CommandItem(
                id: "action.runTennis",
                title: "Run Tennis Bot",
                subtitle: "Start the Tennis TV bot on GitHub now",
                icon: .symbol("play.circle.fill", TennisPalette.ball),
                kind: .action,
                keywords: ["tennis", "bot", "run", "predictions", "picks"]
            ) {
                tennis.runNow()
                notch.open(to: .tennis)
            })
            list.append(CommandItem(
                id: "action.tennis",
                title: "Tennis Bot",
                subtitle: tennis.statusText,
                icon: .symbol("tennisball.fill", TennisPalette.ball),
                kind: .action,
                keywords: ["tennis", "picks", "superbru", "scout"]
            ) { notch.open(to: .tennis) })
        }
        if settings.screenshotsEnabled {
            list.append(CommandItem(
                id: "action.screenshots",
                title: "Screenshots",
                subtitle: shots.recent.isEmpty ? shots.statusText : "\(shots.recent.count) recent",
                icon: .symbol("camera.viewfinder", Color(red: 0.4, green: 0.6, blue: 1.0)),
                kind: .action,
                keywords: ["screenshot", "screen shot", "capture", "shots"]
            ) { notch.open(to: .screenshots) })
            if let latest = shots.recent.first {
                list.append(CommandItem(
                    id: "action.copyScreenshot",
                    title: "Copy Latest Screenshot",
                    subtitle: "Taken \(TennisBotData.ago(latest.date))",
                    icon: .symbol("doc.on.doc.fill", Color(red: 0.4, green: 0.6, blue: 1.0)),
                    kind: .action,
                    keywords: ["screenshot", "copy", "paste"]
                ) { shots.copy(latest) })
            }
        }
        return list
    }

    private func orderItems() -> [CommandItem] {
        guard settings.ordersEnabled, let summary = notch.orders.summary else { return [] }
        return summary.orders.map { order in
            let colour = OrdersPalette.swatch(order.swatch) ?? OrdersPalette.business(order.business)
            let status = order.status.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
            let details = [order.businessName, order.item, status, settings.money(order.price)]
                .filter { !$0.isEmpty }
            return CommandItem(
                id: "order." + order.id,
                title: [order.orderID, order.customer].filter { !$0.isEmpty }.joined(separator: " · "),
                subtitle: details.joined(separator: " · "),
                icon: .symbol(OrdersPalette.symbol(order.business), colour),
                kind: .order,
                keywords: [order.orderID, order.customer, order.item, order.businessName]
            ) { OrderTrackService.openApp() }
        }
    }

    private func calculatorItem(_ value: Double) -> CommandItem {
        let shown = Calculator.format(value)
        let plain = Calculator.format(value, grouped: false)
        return CommandItem(
            id: "calc",
            title: "= " + shown,
            subtitle: "Press Return to copy",
            icon: .symbol("equal", Color.orange),
            kind: .calculator,
            score: 1000
        ) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(plain, forType: .string)
            Haptics.tap()
        }
    }

    private func webItems(_ text: String) -> [CommandItem] {
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text
        var items: [CommandItem] = []
        if let google = URL(string: "https://www.google.com/search?q=" + encoded) {
            items.append(CommandItem(
                id: "web.google",
                title: "Search the web for “\(text)”",
                subtitle: "Google",
                icon: .symbol("magnifyingglass", Color.white.opacity(0.8)),
                kind: .web
            ) { NSWorkspace.shared.open(google) })
        }
        if let claude = URL(string: "https://claude.ai/new?q=" + encoded) {
            items.append(CommandItem(
                id: "web.claude",
                title: "Ask Claude “\(text)”",
                subtitle: "claude.ai",
                icon: .symbol("sparkles", Color(red: 0.85, green: 0.47, blue: 0.34)),
                kind: .web
            ) { NSWorkspace.shared.open(claude) })
        }
        return items
    }

    // MARK: - Helpers

    private static func runTool(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
    }

    /// Through System Events; macOS asks once to allow it.
    private static func toggleDarkMode() {
        let source = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
    }

    // MARK: - Snapshots

    var appCount: Int { apps.count }

    func setPreviewQuery(_ text: String) {
        if inAnswerMode { resetAnswers() }
        query = text
        update()
    }
}
