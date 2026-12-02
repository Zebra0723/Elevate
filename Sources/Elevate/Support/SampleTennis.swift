import Foundation

/// Made-up TennisTVBot data, shaped like GitHub's API replies, for snapshots
/// and the Customise preview. It goes through the same parsing as the real
/// replies, so the preview shows what the real thing would.
enum SampleTennis {
    typealias JSON = [String: Any]

    static let picksFile = "atp-finals-2026-2026-11-15T09-12-44-120Z.json"

    static func summary(now: Date = Date()) -> TennisBotSummary {
        var summary = TennisBotSummary()
        summary.runs = TennisBotData.runs(from: roundTrip(runs(now: now)), now: now)
        if let file = TennisBotData.newestPicksFile(from: roundTrip(listing())) {
            summary.picks = TennisBotData.picks(from: roundTrip(picksRecord(now: now)), file: file)
        }
        summary.scout = TennisBotData.scout(from: roundTrip(scout(now: now)))
        summary.accuracy = TennisBotData.accuracy(from: roundTrip(["totalPredicted": 214, "overallAccuracy": 0.642] as JSON))
        return summary
    }

    /// The main bot, failing, for the failure pop-up.
    static func failedRun(now: Date = Date()) -> TennisBotRun {
        TennisBotRun(
            id: ".github/workflows/predict.yml",
            workflow: "Tennis TV Predictions",
            name: "Tennis TV",
            state: .failure,
            at: now.addingTimeInterval(-180),
            url: TennisBotData.actionsURL
        )
    }

    // MARK: - GitHub-shaped replies

    static func runs(now: Date) -> JSON {
        func stamp(_ hoursAgo: Double) -> String {
            ISO8601DateFormatter().string(from: now.addingTimeInterval(-hoursAgo * 3600))
        }
        func run(_ id: Int, _ file: String, _ name: String, status: String, conclusion: String?, hoursAgo: Double, event: String = "schedule") -> JSON {
            var entry: JSON = [
                "id": id,
                "name": name,
                "path": ".github/workflows/\(file)",
                "event": event,
                "status": status,
                "created_at": stamp(hoursAgo + 0.1),
                "run_started_at": stamp(hoursAgo + 0.1),
                "updated_at": stamp(hoursAgo),
                "html_url": "https://github.com/\(TennisBotData.repo)/actions/runs/\(id)",
            ]
            if let conclusion {
                entry["conclusion"] = conclusion
            } else {
                entry["conclusion"] = NSNull()
            }
            return entry
        }
        // Newest first, as GitHub lists them.
        let list: [JSON] = [
            run(9, "scout.yml", "Free Game Scout", status: "in_progress", conclusion: nil, hoursAgo: 0.02),
            run(8, "predict.yml", "Tennis TV Predictions", status: "completed", conclusion: "success", hoursAgo: 2.2),
            run(7, "predict-uk-vpn.yml", "Tennis TV Predictions (UK VPN)", status: "completed", conclusion: "failure", hoursAgo: 3.1),
            run(6, "superbru.yml", "Superbru Picks", status: "completed", conclusion: "success", hoursAgo: 5.4),
            run(5, "predict.yml", "Tennis TV Predictions", status: "completed", conclusion: "success", hoursAgo: 8.2),
            run(4, "predict-test.yml", "Predict (test)", status: "completed", conclusion: "success", hoursAgo: 30, event: "workflow_dispatch"),
            run(3, "refresh-roster.yml", "Refresh Roster", status: "completed", conclusion: "success", hoursAgo: 70),
        ]
        return ["total_count": list.count, "workflow_runs": list]
    }

    static func listing() -> [JSON] {
        let names = [
            "atp-finals-2026-2026-11-08T08-40-02-311Z.json",
            picksFile,
            "paris-masters-2026-2026-10-27T10-05-51-007Z.json",
        ]
        return names.enumerated().map { index, name -> JSON in
            [
                "name": name,
                "path": "reports/predictions/\(name)",
                "sha": "5a3p1e\(index)",
                "type": "file",
                "html_url": "https://github.com/\(TennisBotData.repo)/blob/\(TennisBotData.branch)/reports/predictions/\(name)",
            ]
        }
    }

    static func picksRecord(now: Date) -> JSON {
        func pick(_ a: String, _ b: String, winner: String, _ confidence: Int) -> JSON {
            ["playerA": a, "playerB": b, "predictedWinner": winner, "confidence": confidence, "upsetProbability": 100 - confidence, "keyFactors": ["Form"]]
        }
        let predictions: [JSON] = [
            pick("Jannik Sinner", "Taylor Fritz", winner: "Jannik Sinner", 74),
            pick("Alex de Minaur", "Carlos Alcaraz", winner: "Carlos Alcaraz", 68),
            pick("Novak Djokovic", "Holger Rune", winner: "Novak Djokovic", 61),
            pick("Casper Ruud", "Alexander Zverev", winner: "Alexander Zverev", 57),
            pick("Ben Shelton", "Daniil Medvedev", winner: "Ben Shelton", 52),
            pick("Jack Draper", "Lorenzo Musetti", winner: "Jack Draper", 55),
        ]
        return [
            "competition": "ATP Finals 2026",
            "surface": "Hard (indoor)",
            "tour": "ATP",
            "submittedAt": ISO8601DateFormatter().string(from: now.addingTimeInterval(-2.2 * 3600)),
            "predictions": predictions,
        ]
    }

    static func scout(now: Date) -> JSON {
        func candidate(_ title: String, _ status: String) -> JSON {
            ["source": "Example", "category": "free-to-play", "title": title, "url": "https://example.com/play", "status": status, "note": ""]
        }
        let results: [JSON] = [
            ["source": "Example", "url": "https://example.com", "ok": true, "candidates": [
                candidate("Bracket Challenge Bracket Challenge", "open"),
                candidate("Daily Picks", "open"),
                candidate("Menu", "open"),
                candidate("Season Predictor", "closed"),
            ]],
        ]
        return ["ranAt": ISO8601DateFormatter().string(from: now.addingTimeInterval(-20 * 3600)), "results": results]
    }

    /// Through JSONSerialization and back, as the real replies arrive.
    private static func roundTrip(_ value: Any) -> Any? {
        guard let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }
}
