import AppKit

/// Keeps track of TennisTVBot through GitHub's API: its bots' runs, the
/// latest picks, the free-game scout and accuracy. Checks every 5 minutes, on
/// wake, and when the Tennis tab opens if the last check is over a minute old.
@MainActor
final class TennisBotService: ObservableObject {
    enum Status: Equatable {
        case loading
        /// No saved token and no GitHub CLI login.
        case notConnected
        case tokenRejected
        /// The token works but can't see TennisTVBot (or its Actions).
        case noAccess
        case failed(String)
        case ready
    }

    enum RunRequest: Equatable {
        case sending
        case started
        case failed(String)
    }

    @Published private(set) var summary: TennisBotSummary?
    @Published private(set) var status: Status = .loading
    @Published private(set) var tokenSource: GitHubToken.Source?
    @Published private(set) var lastChecked: Date?
    @Published private(set) var runRequest: RunRequest?

    var onNewPicks: (@MainActor (TennisPicks) -> Void)?
    var onFailure: (@MainActor (TennisBotRun) -> Void)?

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var refreshing = false
    /// A check was asked for while one was running (say, a new token was saved).
    private var refreshAgain = false
    private var isPreview = false
    private var picksCache: (sha: String, picks: TennisPicks)?
    private var runRequestTask: Task<Void, Never>?

    private enum Key {
        static let lastPicks = "tennisLastPicksFile"
        static let lastStates = "tennisLastRunStates"
    }

    // MARK: - Lifecycle

    /// Starts checking. Checks are skipped while the Tennis tab is turned off.
    func start() {
        guard timer == nil, !isPreview else { return }
        let wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        observers.append(wake)
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    /// Checks again if the last check is more than a minute old.
    func refreshIfStale() {
        guard let lastChecked, Date().timeIntervalSince(lastChecked) < 60 else {
            refresh()
            return
        }
    }

    func refresh(force: Bool = false) {
        guard !isPreview, force || AppSettings.shared.tennisEnabled else { return }
        guard !refreshing else {
            refreshAgain = true
            return
        }
        refreshing = true
        let cached = picksCache
        Task { @MainActor [weak self] in
            let result = await TennisBotService.fetch(cachedPicks: cached)
            self?.finish(result)
        }
    }

    private func finish(_ result: FetchResult) {
        refreshing = false
        lastChecked = Date()
        if refreshAgain {
            refreshAgain = false
            refresh(force: true)
        }
        switch result {
        case .notConnected:
            tokenSource = nil
            status = .notConnected
            summary = nil
        case .rejected(let source):
            tokenSource = source
            status = .tokenRejected
        case .noAccess(let source):
            tokenSource = source
            status = .noAccess
        case .failed(let source, let reason):
            tokenSource = source
            if summary == nil { status = .failed(reason) }
        case .loaded(let source, let fresh, let picksSHA):
            tokenSource = source
            status = .ready
            if let picks = fresh.picks, let picksSHA { picksCache = (picksSHA, picks) }
            if fresh != summary { summary = fresh }
            announce(fresh)
        }
    }

    // MARK: - Token

    /// Saves a pasted token and checks it straight away.
    func saveToken(_ token: String) -> Bool {
        let ok = GitHubToken.save(token)
        if ok {
            picksCache = nil
            refresh(force: true)
        }
        return ok
    }

    func removeToken() {
        GitHubToken.remove()
        summary = nil
        picksCache = nil
        refresh(force: true)
    }

    // MARK: - Run now

    /// Starts the Tennis TV bot's workflow. Needs a token allowed to run Actions.
    func runNow() {
        guard runRequest != .sending, !isPreview else { return }
        runRequest = .sending
        Task { @MainActor [weak self] in
            let outcome = await TennisBotService.dispatch()
            guard let self else { return }
            self.runRequest = outcome
            if outcome == .started {
                // GitHub takes a few seconds to list the new run.
                try? await Task.sleep(for: .seconds(6))
                self.refresh()
            }
            self.runRequestTask?.cancel()
            self.runRequestTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled else { return }
                self?.runRequest = nil
            }
        }
    }

    // MARK: - Pop-ups

    /// New picks since last time, and bots that were fine and now fail.
    private func announce(_ summary: TennisBotSummary) {
        let defaults = UserDefaults.standard
        if let picks = summary.picks {
            let last = defaults.string(forKey: Key.lastPicks)
            if let last, last != picks.file,
               let stamp = TennisBotData.submissionStamp(picks.file),
               let lastStamp = TennisBotData.submissionStamp(last), stamp > lastStamp {
                onNewPicks?(picks)
            }
            if last != picks.file { defaults.set(picks.file, forKey: Key.lastPicks) }
        }

        var states = defaults.dictionary(forKey: Key.lastStates) as? [String: String] ?? [:]
        for run in summary.runs where [.success, .failure].contains(run.state) {
            if run.state == .failure, states[run.id] == TennisRunState.success.rawValue {
                onFailure?(run)
            }
            states[run.id] = run.state.rawValue
        }
        defaults.set(states, forKey: Key.lastStates)
    }

    // MARK: - What the notch shows

    /// A red dot on the Tennis tab: the main bot's latest run failed.
    var hasProblem: Bool {
        summary?.mainRun?.state == .failure
    }

    var statusText: String {
        switch status {
        case .loading: return "Checking GitHub…"
        case .notConnected: return "Not connected"
        case .tokenRejected: return "GitHub didn't accept the token"
        case .noAccess: return "The token can't see TennisTVBot"
        case .failed(let reason): return "Couldn't reach GitHub: \(reason)"
        case .ready:
            guard let summary else { return "Connected" }
            var parts = ["Connected"]
            if tokenSource == .githubCLI { parts[0] = "Connected with the GitHub CLI" }
            if let main = summary.mainRun {
                parts.append("Tennis TV \(main.state == .failure ? "failed" : "ran") \(TennisBotData.ago(main.at))")
            }
            return parts.joined(separator: ", ")
        }
    }

    // MARK: - Previews

    func setPreview(_ summary: TennisBotSummary?, status: Status = .ready) {
        isPreview = true
        self.summary = summary
        self.status = summary == nil && status == .ready ? .notConnected : status
        tokenSource = summary == nil ? nil : .saved
        lastChecked = Date()
    }

    // MARK: - GitHub

    enum FetchResult: Sendable {
        case notConnected
        case rejected(GitHubToken.Source)
        case noAccess(GitHubToken.Source)
        case failed(GitHubToken.Source, String)
        case loaded(GitHubToken.Source, TennisBotSummary, picksSHA: String?)
    }

    private struct Response {
        let status: Int
        let json: Any?
    }

    nonisolated static func fetch(cachedPicks: (sha: String, picks: TennisPicks)?) async -> FetchResult {
        let resolved = await Task.detached(priority: .utility) { GitHubToken.resolve() }.value
        guard let resolved else { return .notConnected }
        let token = resolved.token
        let source = resolved.source
        let repo = TennisBotData.repo
        let branch = TennisBotData.branch

        async let runsCall = get("repos/\(repo)/actions/runs?per_page=50", token: token)
        async let listCall = get("repos/\(repo)/contents/reports/predictions?ref=\(branch)", token: token)
        async let scoutCall = get("repos/\(repo)/contents/reports/scouting/latest.json?ref=\(branch)", token: token, raw: true)
        async let statsCall = get("repos/\(repo)/contents/reports/cumulative-stats.json?ref=\(branch)", token: token, raw: true)
        let (runs, list, scout, stats) = await (runsCall, listCall, scoutCall, statsCall)

        let statuses = [runs, list, scout].compactMap { $0?.status }
        if statuses.contains(401) { return .rejected(source) }
        if !statuses.isEmpty, statuses.allSatisfy({ $0 == 403 || $0 == 404 }) { return .noAccess(source) }
        guard runs?.status == 200 || list?.status == 200 else {
            let code = runs?.status ?? list?.status
            return .failed(source, code.map { "error \($0)" } ?? "no connection")
        }

        var summary = TennisBotSummary()
        if runs?.status == 200 {
            summary.runs = TennisBotData.runs(from: runs?.json)
        }
        var picksSHA: String?
        if list?.status == 200, let file = TennisBotData.newestPicksFile(from: list?.json) {
            if let cachedPicks, cachedPicks.sha == file.sha, !file.sha.isEmpty {
                summary.picks = cachedPicks.picks
                picksSHA = file.sha
            } else if let record = await get(contentsPath(file.path), token: token, raw: true), record.status == 200 {
                summary.picks = TennisBotData.picks(from: record.json, file: file)
                picksSHA = file.sha
            }
        }
        if scout?.status == 200 { summary.scout = TennisBotData.scout(from: scout?.json) }
        if stats?.status == 200 { summary.accuracy = TennisBotData.accuracy(from: stats?.json) }
        return .loaded(source, summary, picksSHA: picksSHA)
    }

    private nonisolated static func contentsPath(_ path: String) -> String {
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return "repos/\(TennisBotData.repo)/contents/\(encoded)?ref=\(TennisBotData.branch)"
    }

    private nonisolated static func makeRequest(_ path: String, token: String, raw: Bool = false) -> URLRequest? {
        guard let url = URL(string: "https://api.github.com/" + path) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(raw ? "application/vnd.github.raw+json" : "application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("Elevate", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// nil when there was no answer at all (offline).
    private nonisolated static func get(_ path: String, token: String, raw: Bool = false) async -> Response? {
        guard let request = makeRequest(path, token: token, raw: raw),
              let reply = try? await URLSession.shared.data(for: request),
              let http = reply.1 as? HTTPURLResponse else { return nil }
        return Response(status: http.statusCode, json: try? JSONSerialization.jsonObject(with: reply.0))
    }

    nonisolated static func dispatch() async -> RunRequest {
        let resolved = await Task.detached(priority: .userInitiated) { GitHubToken.resolve() }.value
        guard let token = resolved?.token,
              var request = makeRequest("repos/\(TennisBotData.repo)/actions/workflows/\(TennisBotData.mainWorkflow)/dispatches", token: token)
        else { return .failed("Not connected") }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["ref": TennisBotData.branch])
        guard let reply = try? await URLSession.shared.data(for: request),
              let http = reply.1 as? HTTPURLResponse else { return .failed("No connection") }
        switch http.statusCode {
        case 204: return .started
        case 401: return .failed("Token not accepted")
        case 403, 404: return .failed("The token isn't allowed to run Actions")
        default: return .failed("GitHub said \(http.statusCode)")
        }
    }
}
