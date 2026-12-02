import Foundation

/// Plain text of what Elevate sees of TennisTVBot, for
/// `Elevate --tennis-report` in Terminal.
enum TennisReport {
    static func text(_ result: TennisBotService.FetchResult, now: Date = Date()) -> String {
        switch result {
        case .notConnected:
            return "Not connected: no token saved in Customise, and no GitHub CLI login."
        case .rejected(let source):
            return "GitHub didn't accept the token (\(name(source))). It may have expired."
        case .noAccess(let source):
            return "The token (\(name(source))) can't see \(TennisBotData.repo). Give it Contents and Actions access to that repository."
        case .failed(let source, let reason):
            return "Couldn't read GitHub (\(name(source))): \(reason)"
        case .loaded(let source, let summary, _):
            var lines = ["Connected to \(TennisBotData.repo) (\(name(source)))", "", "Bots:"]
            if summary.runs.isEmpty { lines.append("  no runs") }
            for run in summary.runs {
                lines.append("  \(run.name): \(run.state.rawValue), \(TennisBotData.ago(run.at, now: now)) (\(run.workflow))")
            }
            lines.append("")
            if let picks = summary.picks {
                lines.append("Latest picks: \(picks.competition), \(picks.picks.count) picks (\(picks.file))")
                for pick in picks.picks {
                    let loser = pick.loser.isEmpty ? "" : " over \(pick.loser)"
                    lines.append("  \(pick.winner)\(loser), \(pick.confidence)%")
                }
            } else {
                lines.append("Latest picks: none found")
            }
            if let scout = summary.scout {
                lines.append("")
                lines.append("Scout: \(scout.open) free games open")
                for game in scout.games { lines.append("  \(game.title)") }
            }
            if let accuracy = summary.accuracy {
                lines.append("")
                lines.append("Accuracy: \(Int(accuracy.percent.rounded()))% of \(accuracy.predicted)")
            }
            return lines.joined(separator: "\n")
        }
    }

    private static func name(_ source: GitHubToken.Source) -> String {
        switch source {
        case .saved: return "token from Customise"
        case .githubCLI: return "GitHub CLI login"
        }
    }
}
