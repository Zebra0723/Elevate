import AppKit

/// Keeps an up-to-date summary of OrderTrack's orders for the notch.
///
/// Reads OrderTrack's data file directly (it never writes to it), so it works
/// whether or not OrderTrack is open. The folder is watched, so a save in
/// OrderTrack, including an order from Comet, shows up within a second. It is
/// also re-read every minute so "due today" and "overdue" roll over on time.
@MainActor
final class OrderTrackService: ObservableObject {
    enum Status: Equatable {
        case loading
        case notFound
        case unreadable(String)
        case ready
    }

    nonisolated static let bundleID = "com.zebra0723.ordertrack"

    @Published private(set) var summary: OrdersSummary?
    @Published private(set) var status: Status = .loading
    @Published private(set) var isAppRunning = false
    @Published private(set) var isAppInstalled = false

    /// New orders since the last look, newest first.
    var onNewOrders: (@MainActor ([OrderInfo]) -> Void)?
    /// Overdue and due-today items not yet shown today. Returns whether they
    /// were shown; if not, they are offered again a minute later.
    var onReminders: (@MainActor ([OrderAttention]) -> Bool)?

    private var folderSource: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var debounce: Task<Void, Never>?
    private var loading = false
    private var loadAgain = false
    private var observers: [NSObjectProtocol] = []
    private var isPreview = false

    private enum Key {
        static let lastSeen = "orderTrackLastSeenCreatedAt"
        static let reminded = "orderTrackReminded"
    }

    // MARK: - Lifecycle

    func start() {
        guard timer == nil, !isPreview else { return }
        refreshAppState()

        let workspace = NSWorkspace.shared.notificationCenter
        let appKey = NSWorkspace.applicationUserInfoKey
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let observer = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    let app = note.userInfo?[appKey] as? NSRunningApplication
                    guard app?.bundleIdentifier == OrderTrackService.bundleID else { return }
                    self?.refreshAppState()
                }
            }
            observers.append(observer)
        }
        // Coming back from sleep: dates may have rolled over.
        let wake = workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        observers.append(wake)

        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    /// Reads the data file again in the background.
    func reload() {
        guard !isPreview else { return }
        if loading {
            loadAgain = true
            return
        }
        loading = true
        let now = Date()
        DispatchQueue.global(qos: .utility).async {
            let result = OrderTrackData.load(now: now)
            onMain { [weak self] in
                self?.finish(result, now: now)
            }
        }
    }

    private func finish(_ result: OrderTrackData.LoadResult, now: Date) {
        loading = false
        switch result {
        case .notFound:
            status = .notFound
            summary = nil
        case .failed(let reason):
            // Keep showing the last good summary; OrderTrack may be mid-save.
            if summary == nil { status = .unreadable(reason) }
        case .loaded(let fresh):
            status = .ready
            if fresh != summary { summary = fresh }
            noticeNewOrders(fresh, now: now)
            offerReminders(fresh, now: now)
        }
        watchFolder()
        if loadAgain {
            loadAgain = false
            reload()
        }
    }

    // MARK: - Watching the folder

    /// OrderTrack saves by writing a temporary file and renaming it over the
    /// old one, which changes the folder, so the folder is what's watched.
    private func watchFolder() {
        guard folderSource == nil else { return }
        let descriptor = open(OrderTrackData.folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.folderSource else { return }
                if !source.data.isDisjoint(with: [.delete, .rename]) {
                    // The folder itself went away; look for it again on the next reload.
                    source.cancel()
                    self.folderSource = nil
                }
                self.scheduleReload()
            }
        }
        source.setCancelHandler {
            close(descriptor)
        }
        folderSource = source
        source.resume()
    }

    private func scheduleReload() {
        debounce?.cancel()
        debounce = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled else { return }
            self.reload()
        }
    }

    // MARK: - New orders and reminders

    private func noticeNewOrders(_ summary: OrdersSummary, now: Date) {
        let defaults = UserDefaults.standard
        let newest = summary.recent.first?.createdAt.timeIntervalSince1970
        guard let lastSeen = defaults.object(forKey: Key.lastSeen) as? Double else {
            // First run: start from now, without announcing old orders.
            defaults.set(max(newest ?? 0, now.timeIntervalSince1970), forKey: Key.lastSeen)
            return
        }
        let fresh = summary.recent.filter {
            $0.createdAt.timeIntervalSince1970 > lastSeen && now.timeIntervalSince($0.createdAt) < 2 * 86_400
        }
        if let newest, newest > lastSeen {
            defaults.set(newest, forKey: Key.lastSeen)
        }
        if !fresh.isEmpty {
            onNewOrders?(fresh)
        }
    }

    /// Overdue and due-today items pop up once a day each, when you're at the Mac.
    private func offerReminders(_ summary: OrdersSummary, now: Date) {
        let defaults = UserDefaults.standard
        let today = OrderTrackData.dayString(now, .current)
        var shown = (defaults.dictionary(forKey: Key.reminded) as? [String: String] ?? [:]).filter { $0.value == today }
        let due = summary.attention.filter { $0.remind && shown[$0.id] == nil }
        guard !due.isEmpty, Self.secondsSinceInput < 120 else {
            defaults.set(shown, forKey: Key.reminded)
            return
        }
        if onReminders?(due) == true {
            for item in due { shown[item.id] = today }
        }
        defaults.set(shown, forKey: Key.reminded)
    }

    /// How long since the last key press, click or pointer move.
    private static var secondsSinceInput: Double {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    // MARK: - OrderTrack the app

    private func refreshAppState() {
        isAppRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
        isAppInstalled = isAppRunning || NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) != nil
    }

    /// Brings OrderTrack to the front, opening it if needed. Its window comes
    /// back even if it was closed to the background.
    static func openApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    // MARK: - What the notch lists

    /// "Needs attention", plus a warning when Comet can't reach OrderTrack.
    var attention: [OrderAttention] {
        guard let summary else { return [] }
        var items = summary.attention
        if summary.cometEnabled && !isAppRunning {
            items.insert(OrderAttention(
                id: "app-closed",
                kind: .appClosed,
                tone: .warn,
                title: "OrderTrack is closed",
                subtitle: "Comet can't take orders until it's open",
                privateSubtitle: "Comet can't take orders until it's open",
                rank: 0,
                remind: false
            ), at: 0)
        }
        return items
    }

    /// Something overdue or out of stock: puts a red dot on the Orders tab.
    var hasUrgent: Bool {
        attention.contains { $0.tone == .bad }
    }

    var statusText: String {
        switch status {
        case .loading:
            return "Looking for OrderTrack…"
        case .notFound:
            return isAppInstalled ? "No orders saved yet" : "OrderTrack isn't on this Mac"
        case .unreadable(let reason):
            return "Couldn't read orders: \(reason)"
        case .ready:
            guard let summary else { return "Ready" }
            let needs = attention.count
            var text = "\(summary.total) order\(summary.total == 1 ? "" : "s"), \(summary.open) open"
            if needs > 0 { text += ", \(needs) need\(needs == 1 ? "s" : "") you" }
            return text
        }
    }

    // MARK: - Previews

    /// Shows made-up orders, for snapshots and the Customise preview.
    func setPreview(_ summary: OrdersSummary?, status: Status = .ready, appRunning: Bool = true) {
        isPreview = true
        self.summary = summary
        self.status = summary == nil && status == .ready ? .notFound : status
        isAppRunning = appRunning
        isAppInstalled = true
    }
}
