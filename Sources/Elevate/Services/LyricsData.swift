import Foundation

/// One timed line of synced lyrics. Empty text is an instrumental gap.
struct LyricLine: Codable, Equatable, Sendable {
    let time: Double
    let text: String
}

struct Lyrics: Codable, Equatable, Sendable {
    /// Timed lines in order. Empty when there are no synced lyrics.
    let lines: [LyricLine]
    let instrumental: Bool

    var isSynced: Bool { !lines.isEmpty }

    /// The line being sung at `seconds`, or nil before the first one.
    func index(at seconds: Double) -> Int? {
        var low = 0
        var high = lines.count - 1
        var found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= seconds {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }
}

/// Reads LRCLIB's replies (lrclib.net/api/get and /api/search).
enum LyricsData {
    private static let stamp = try? NSRegularExpression(pattern: #"^\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]"#)

    /// LRC text: "[01:02.34] words". A line can carry several times, and
    /// tags like "[ar: …]" are skipped.
    static func parseLRC(_ text: String) -> [LyricLine] {
        guard let stamp else { return [] }
        var out: [LyricLine] = []
        for rawLine in text.components(separatedBy: .newlines) {
            var rest = rawLine.trimmingCharacters(in: .whitespaces)
            var times: [Double] = []
            while let match = stamp.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
                  let whole = Range(match.range, in: rest),
                  let minutesRange = Range(match.range(at: 1), in: rest),
                  let secondsRange = Range(match.range(at: 2), in: rest) {
                let minutes = Double(rest[minutesRange]) ?? 0
                let seconds = Double(rest[secondsRange].replacingOccurrences(of: ":", with: ".")) ?? 0
                times.append(minutes * 60 + seconds)
                rest = String(rest[whole.upperBound...])
            }
            let words = rest.trimmingCharacters(in: .whitespaces)
            for time in times {
                out.append(LyricLine(time: time, text: words))
            }
        }
        // Keep the file's order for lines sharing a time.
        return out.enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
    }

    /// One LRCLIB record.
    static func lyrics(from json: Any?) -> Lyrics? {
        guard let record = json as? [String: Any] else { return nil }
        let synced = (record["syncedLyrics"] as? String).map(parseLRC) ?? []
        return Lyrics(lines: synced, instrumental: record["instrumental"] as? Bool ?? false)
    }

    /// The best of /api/search's results: synced, about the same length, and
    /// ideally the same title. LRCLIB lists the closest matches first.
    static func best(from json: Any?, title: String, duration: Double) -> Lyrics? {
        let records = json as? [[String: Any]] ?? []
        var best: (score: Int, lyrics: Lyrics)?
        for record in records {
            guard let lyrics = lyrics(from: record), lyrics.isSynced || lyrics.instrumental else { continue }
            let length = (record["duration"] as? NSNumber)?.doubleValue ?? 0
            if duration > 0, length > 0, abs(length - duration) > 4 { continue }
            var score = lyrics.isSynced ? 2 : 0
            if same(clean(record["trackName"] as? String ?? ""), clean(title)) { score += 1 }
            if best == nil || score > best!.score { best = (score, lyrics) }
        }
        return best?.lyrics
    }

    /// Spotify titles carry extras LRCLIB often doesn't:
    /// "Song - Remastered 2011", "Song (feat. Someone)".
    static func clean(_ title: String) -> String {
        var text = title
        if let dash = text.range(of: " - ") {
            text = String(text[..<dash.lowerBound])
        }
        text = text.replacingOccurrences(
            of: #"\s*[\(\[](feat\.?|ft\.|with|from)\s[^\)\]]*[\)\]]"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The first artist of "A, B" or "A & B".
    static func mainArtist(_ artist: String) -> String {
        let first = artist.components(separatedBy: ", ").first ?? artist
        return (first.components(separatedBy: " & ").first ?? first).trimmingCharacters(in: .whitespaces)
    }

    static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
