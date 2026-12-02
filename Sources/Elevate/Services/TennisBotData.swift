import Foundation

// What the notch shows about TennisTVBot, read from GitHub: the bots'
// latest Actions runs, the newest picks the bot submitted
// (reports/predictions), the free-game scout (reports/scouting/latest.json)
// and, once results are graded, overall accuracy (reports/cumulative-stats.json).

enum TennisRunState: String, Sendable {
    case queued
    case running
    case success
    case failure
    case cancelled
    case skipped
}

/// The latest run of one of the bot's workflows.
struct TennisBotRun: Equatable, Identifiable, Sendable {
    /// The workflow file, like ".github/workflows/predict.yml".
    let id: String
    /// The workflow's own name, like "Tennis TV Predictions".
    let workflow: String
    /// Short name for the notch, like "Tennis TV".
    let name: String
    let state: TennisRunState
    /// When it finished, or started if it's still going.
    let at: Date
    let url: URL?
}

struct TennisPick: Equatable, Identifiable, Sendable {
    let id: Int
    let winner: String
    let loser: String
    let confidence: Int
}

/// One competition's submitted picks.
struct TennisPicks: Equatable, Sendable {
    let competition: String
    let surface: String
    let submittedAt: Date?
    let picks: [TennisPick]
    /// The file name, which identifies this submission.
    let file: String
    let url: URL?
}

struct ScoutGame: Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let source: String
    let url: URL?
}

struct TennisScout: Equatable, Sendable {
    let ranAt: Date?
    let open: Int
    let games: [ScoutGame]
}

struct TennisAccuracy: Equatable, Sendable {
    /// 0 to 100.
    let percent: Double
    let predicted: Int
}

struct TennisBotSummary: Equatable, Sendable {
    var runs: [TennisBotRun] = []
    var picks: TennisPicks?
    var scout: TennisScout?
    var accuracy: TennisAccuracy?

    /// The main bot, the one that plays Tennis TV's game.
    var mainRun: TennisBotRun? {
        runs.first { $0.id.hasSuffix("/predict.yml") }
    }
}

enum TennisBotData {
    static let repo = "Zebra0723/TennisTVBot"
    static let branch = "main"
    /// The workflow "Run now" starts.
    static let mainWorkflow = "predict.yml"

    static var repoURL: URL { URL(string: "https://github.com/\(repo)")! }
    static var actionsURL: URL { URL(string: "https://github.com/\(repo)/actions")! }
    static var scoutURL: URL { URL(string: "https://github.com/\(repo)/blob/\(branch)/reports/scouting/latest.md")! }

    /// GitHub's new fine-grained token page, filled in as far as GitHub allows.
    /// The repository still has to be picked by hand.
    static var newTokenURL: URL {
        var parts = URLComponents(string: "https://github.com/settings/personal-access-tokens/new")!
        parts.queryItems = [
            URLQueryItem(name: "name", value: "Elevate notch"),
            URLQueryItem(name: "description", value: "Lets Elevate show TennisTVBot in the notch"),
            URLQueryItem(name: "target_name", value: repo.components(separatedBy: "/")[0]),
            URLQueryItem(name: "contents", value: "read"),
            URLQueryItem(name: "actions", value: "write"),
        ]
        return parts.url!
    }

    /// Scheduled workflows, in the order the notch lists them, with short names.
    static let knownWorkflows: [(file: String, name: String)] = [
        ("predict.yml", "Tennis TV"),
        ("superbru.yml", "Superbru"),
        ("predict-uk-vpn.yml", "UK VPN"),
        ("scout.yml", "Scout"),
        ("refresh-roster.yml", "Roster"),
    ]

    // MARK: - Actions runs

    /// The newest run of each workflow, from GET /repos/{repo}/actions/runs.
    /// Known workflows come first; others show only if they ran on a schedule
    /// in the last week.
    static func runs(from json: Any?, now: Date = Date()) -> [TennisBotRun] {
        let list = (json as? [String: Any])?["workflow_runs"] as? [[String: Any]] ?? []
        var newest: [String: [String: Any]] = [:]
        var firstSeen: [String] = []
        for run in list {
            let path = run["path"] as? String ?? ""
            guard !path.isEmpty else { continue }
            if newest[path] == nil {
                newest[path] = run
                firstSeen.append(path)
            }
        }

        var out: [TennisBotRun] = []
        for path in firstSeen {
            guard let run = newest[path] else { continue }
            let file = (path as NSString).lastPathComponent
            let known = knownWorkflows.firstIndex { $0.file == file }
            let created = date(run["created_at"]) ?? .distantPast
            if known == nil {
                let scheduled = run["event"] as? String == "schedule"
                guard scheduled, now.timeIntervalSince(created) < 7 * 86_400 else { continue }
            }
            let workflow = run["name"] as? String ?? file
            let state = runState(status: run["status"] as? String, conclusion: run["conclusion"] as? String)
            let at = state == .running || state == .queued
                ? (date(run["run_started_at"]) ?? created)
                : (date(run["updated_at"]) ?? created)
            out.append(TennisBotRun(
                id: path,
                workflow: workflow,
                name: known.map { knownWorkflows[$0].name } ?? workflow,
                state: state,
                at: at,
                url: (run["html_url"] as? String).flatMap(URL.init(string:))
            ))
        }
        let rank = { (run: TennisBotRun) -> Int in
            knownWorkflows.firstIndex { run.id.hasSuffix("/" + $0.file) } ?? knownWorkflows.count
        }
        return out.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    static func runState(status: String?, conclusion: String?) -> TennisRunState {
        switch status {
        case "queued", "waiting", "pending", "requested": return .queued
        case "in_progress": return .running
        default: break
        }
        switch conclusion {
        case "success": return .success
        case "cancelled": return .cancelled
        case "skipped", "neutral": return .skipped
        default: return .failure
        }
    }

    // MARK: - Picks

    struct PicksFile: Equatable, Sendable {
        let name: String
        let path: String
        let sha: String
        let url: URL?
    }

    /// The newest prediction record, from the reports/predictions folder
    /// listing. Names end in the submission time, so that's what's compared.
    static func newestPicksFile(from json: Any?) -> PicksFile? {
        let entries = json as? [[String: Any]] ?? []
        let files = entries.compactMap { entry -> (stamp: String, file: PicksFile)? in
            guard entry["type"] as? String == "file",
                  let name = entry["name"] as? String, name.hasSuffix(".json"),
                  let stamp = submissionStamp(name),
                  let path = entry["path"] as? String else { return nil }
            let file = PicksFile(
                name: name,
                path: path,
                sha: entry["sha"] as? String ?? "",
                url: (entry["html_url"] as? String).flatMap(URL.init(string:))
            )
            return (stamp, file)
        }
        return files.max { $0.stamp < $1.stamp }?.file
    }

    /// "wimbledon-2026-2026-07-12T13-48-26-808Z.json" → "2026-07-12T13-48-26-808Z".
    static func submissionStamp(_ name: String) -> String? {
        let base = (name as NSString).deletingPathExtension
        guard base.count >= 24 else { return nil }
        let stamp = String(base.suffix(24))
        let pattern = #"^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}-\d{3}Z$"#
        return stamp.range(of: pattern, options: .regularExpression) != nil ? stamp : nil
    }

    static func picks(from json: Any?, file: PicksFile) -> TennisPicks? {
        guard let record = json as? [String: Any] else { return nil }
        let list = record["predictions"] as? [[String: Any]] ?? []
        let picks = list.enumerated().compactMap { index, p -> TennisPick? in
            let a = clean(p["playerA"])
            let b = clean(p["playerB"])
            let winner = clean(p["predictedWinner"])
            guard !winner.isEmpty else { return nil }
            let loser = same(winner, a) ? b : a
            let confidence = (p["confidence"] as? NSNumber)?.doubleValue ?? 0
            return TennisPick(id: index, winner: winner, loser: loser, confidence: Int(confidence.rounded()))
        }
        return TennisPicks(
            competition: clean(record["competition"]).isEmpty ? "Tennis TV" : clean(record["competition"]),
            surface: clean(record["surface"]),
            submittedAt: date(record["submittedAt"]),
            picks: picks,
            file: file.name,
            url: file.url
        )
    }

    // MARK: - Scout

    static func scout(from json: Any?) -> TennisScout? {
        guard let report = json as? [String: Any] else { return nil }
        var games: [ScoutGame] = []
        var open = 0
        for result in report["results"] as? [[String: Any]] ?? [] {
            for candidate in result["candidates"] as? [[String: Any]] ?? [] where candidate["status"] as? String == "open" {
                open += 1
                let title = tidyTitle(clean(candidate["title"]))
                guard title.count > 4, !["menu", "home"].contains(title.lowercased()) else { continue }
                games.append(ScoutGame(
                    id: games.count,
                    title: title,
                    source: clean(candidate["source"]),
                    url: (candidate["url"] as? String).flatMap(URL.init(string:))
                ))
            }
        }
        return TennisScout(ranAt: date(report["ranAt"]), open: open, games: games)
    }

    /// The scout picks up link text twice ("NFL Pick'em NFL Pick'em"); keep one.
    static func tidyTitle(_ title: String) -> String {
        let words = title.split(separator: " ")
        guard words.count >= 2, words.count % 2 == 0 else { return title }
        let half = words.count / 2
        return words[..<half] == words[half...] ? words[..<half].joined(separator: " ") : title
    }

    // MARK: - Accuracy

    static func accuracy(from json: Any?) -> TennisAccuracy? {
        guard let stats = json as? [String: Any],
              let predicted = (stats["totalPredicted"] as? NSNumber)?.intValue, predicted > 0 else { return nil }
        var percent = (stats["overallAccuracy"] as? NSNumber)?.doubleValue ?? 0
        // Stored either as 0...1 or 0...100.
        if percent <= 1 { percent *= 100 }
        return TennisAccuracy(percent: percent, predicted: predicted)
    }

    // MARK: - Helpers

    static func clean(_ value: Any?) -> String {
        (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return precise.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// "2h ago", "3d ago", "now".
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60))m ago"
        case ..<86_400: return "\(Int(seconds / 3600))h ago"
        default: return "\(Int(seconds / 86_400))d ago"
        }
    }

    /// The surname, for tight spaces: "Jannik Sinner" → "Sinner",
    /// "Alex de Minaur" → "de Minaur".
    static func surname(_ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard var start = words.indices.last else { return name }
        // Keep lowercase particles like "de", "van" or "del".
        while start > 1, let first = words[start - 1].first, first.isLowercase {
            start -= 1
        }
        return words[start...].joined(separator: " ")
    }
}
