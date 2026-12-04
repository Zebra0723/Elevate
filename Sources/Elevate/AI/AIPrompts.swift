import Foundation

/// What Elevate tells Apple Intelligence: the standing instructions, the
/// ready-made requests, and a short note of what's on this Mac right now
/// (orders, music, tennis picks) for questions about them.
@MainActor
enum AIPrompts {
    /// For questions.
    static let assistant = """
    You are Elevate, a helpful assistant that lives in the notch of the user's Mac. \
    Answer briefly and directly: a few sentences or a short list. Write plain text; \
    you may use **bold** for a word or two, but no headings or tables. Use British English. \
    When facts about the user's Mac are given with a question, use them, and never make up \
    orders, customers, prices, songs or tennis picks that aren't listed. If you don't know, say so.
    """

    /// For changing a piece of text.
    static let writer = """
    You are a careful writing assistant. You get an instruction and a piece of text. \
    Follow the instruction and reply with only the result: no introduction, no explanation, \
    and no quotation marks around it. Keep the text's language unless asked to translate. \
    Use British English spelling for English text.
    """

    /// The most text sent in one go; the on-device model takes in about
    /// 4,000 tokens in all.
    static let textLimit = 6_000

    // MARK: - Selected text

    enum TextAction: String, CaseIterable, Identifiable {
        case rewrite
        case fix
        case shorter
        case friendlier
        case professional
        case translate
        case summarise
        case reply
        case explain

        var id: String { rawValue }

        var title: String {
            switch self {
            case .rewrite: return "Rewrite"
            case .fix: return "Fix Spelling & Grammar"
            case .shorter: return "Make Shorter"
            case .friendlier: return "Make Friendlier"
            case .professional: return "Make More Professional"
            case .translate: return "Translate to English"
            case .summarise: return "Summarise"
            case .reply: return "Write a Reply"
            case .explain: return "Explain"
            }
        }

        var detail: String {
            switch self {
            case .rewrite: return "Same meaning, reads better"
            case .fix: return "Just the mistakes, nothing else"
            case .shorter: return "Keeps every key point"
            case .friendlier: return "A warmer tone"
            case .professional: return "A polished tone"
            case .translate: return "Into natural English"
            case .summarise: return "A few bullet points"
            case .reply: return "A short, friendly answer to it"
            case .explain: return "In plain words"
            }
        }

        var symbol: String {
            switch self {
            case .rewrite: return "pencil.line"
            case .fix: return "checkmark.seal"
            case .shorter: return "arrow.down.right.and.arrow.up.left"
            case .friendlier: return "face.smiling"
            case .professional: return "briefcase"
            case .translate: return "character.book.closed"
            case .summarise: return "list.bullet"
            case .reply: return "arrowshape.turn.up.left"
            case .explain: return "questionmark.bubble"
            }
        }

        var keywords: [String] {
            switch self {
            case .rewrite: return ["rewrite", "improve", "better", "rephrase", "reword"]
            case .fix: return ["fix", "spelling", "grammar", "proofread", "correct", "typos"]
            case .shorter: return ["shorter", "shorten", "concise", "trim", "condense"]
            case .friendlier: return ["friendly", "friendlier", "warm", "nicer", "casual"]
            case .professional: return ["professional", "formal", "polite", "business"]
            case .translate: return ["translate", "english", "translation"]
            case .summarise: return ["summarise", "summarize", "summary", "tldr", "key points"]
            case .reply: return ["reply", "respond", "answer", "response"]
            case .explain: return ["explain", "what does this mean", "meaning", "simplify"]
            }
        }

        var instruction: String {
            switch self {
            case .rewrite: return "Rewrite this text so it reads better. Keep the meaning, the tone and roughly the length."
            case .fix: return "Correct the spelling, grammar and punctuation in this text. Change nothing else."
            case .shorter: return "Make this text shorter and clearer, keeping every key point."
            case .friendlier: return "Rewrite this text so it sounds warmer and friendlier, keeping the meaning."
            case .professional: return "Rewrite this text so it sounds polished and professional, keeping the meaning."
            case .translate: return "Translate this text into natural English."
            case .summarise: return "Summarise this text in a few short bullet points."
            case .reply: return "Write a short, friendly reply to this message, as the person who received it."
            case .explain: return "Explain this text simply, in a few sentences."
            }
        }

        /// Whether the answer is meant to go in place of the selection.
        var replaces: Bool {
            switch self {
            case .rewrite, .fix, .shorter, .friendlier, .professional, .translate: return true
            case .summarise, .reply, .explain: return false
            }
        }
    }

    static func textRequest(_ instruction: String, text: String) -> String {
        "\(instruction)\n\nText:\n\"\"\"\n\(clip(text))\n\"\"\""
    }

    static func clip(_ text: String) -> String {
        text.count > textLimit ? String(text.prefix(textLimit)) + "…" : text
    }

    // MARK: - Questions

    /// The question, with what Elevate knows that's relevant to it.
    static func question(_ text: String, notch: NotchViewModel, now: Date = Date()) -> String {
        let facts = context(for: text, notch: notch, now: now)
        return "\(text)\n\nFacts about my Mac right now:\n\(facts)"
    }

    static func context(for question: String, notch: NotchViewModel, now: Date = Date()) -> String {
        let words = question.lowercased()
        let summary = AppSettings.shared.ordersEnabled ? notch.orders.summary : nil
        let customers = Set((summary?.orders ?? []).compactMap { $0.customer.split(separator: " ").first?.lowercased() })
            .filter { $0.count > 2 }
        let asksOrders = mentions(words, orderWords) || customers.contains { words.contains($0) }
        let asksMusic = mentions(words, musicWords)
        let asksTennis = AppSettings.shared.tennisEnabled && mentions(words, tennisWords)

        var lines = ["It is \(dateText(now))."]
        if asksOrders, let summary { lines += orderFacts(summary, question: words, now: now) }
        if asksMusic { lines += musicFacts(notch) }
        if asksTennis, let tennis = notch.tennis.summary { lines += tennisFacts(tennis, now: now) }
        return lines.joined(separator: "\n")
    }

    /// A follow-up, with facts only if it's about orders, music or tennis
    /// (earlier facts are still in the chat).
    static func followUp(_ text: String, notch: NotchViewModel, now: Date = Date()) -> String {
        let facts = context(for: text, notch: notch, now: now)
        return facts.contains("\n") ? "\(text)\n\nFacts about my Mac right now:\n\(facts)" : text
    }

    // MARK: - Ready-made requests

    static func songRequest(_ track: NowPlayingTrack, lyrics: Lyrics?) -> String {
        var text = "What is the song \"\(track.title)\" by \(track.artist) about? Answer in a few sentences, and say what the main feeling is."
        let lines = (lyrics?.lines ?? []).map(\.text).filter { !$0.isEmpty }
        if !lines.isEmpty {
            text += " Base it on these lyrics:\n\"\"\"\n" + clip(lines.prefix(60).joined(separator: "\n")) + "\n\"\"\""
        } else {
            text += " If you don't know the song, say so instead of guessing."
        }
        return text
    }

    static func tennisRequest(_ tennis: TennisBotSummary, now: Date = Date()) -> String {
        "Explain my tennis bot's latest picks in plain English in a few short points: which picks it's surest about, " +
            "any that look like upsets, and anything I should keep an eye on.\n\nFacts:\n" +
            tennisFacts(tennis, now: now).joined(separator: "\n")
    }

    static func ordersRequest(_ summary: OrdersSummary, now: Date = Date()) -> String {
        "Give me a quick rundown of my orders: what needs doing today, what's coming up this week, and anything late. " +
            "Keep it short.\n\nFacts:\nIt is \(dateText(now)).\n" +
            orderFacts(summary, question: "", now: now).joined(separator: "\n")
    }

    static func screenshotRequest(_ text: String) -> String {
        "This is the text from a screenshot I just took. Explain briefly what it shows. If it's an error message, " +
            "say what it means and how to fix it. If it's a question or a problem, answer it.\n\nText:\n\"\"\"\n\(clip(text))\n\"\"\""
    }

    // MARK: - Facts

    private static let orderWords = [
        "order", "customer", "sale", "sold", "money", "made", "earn", "revenue", "profit", "income",
        "paid", "pay", "owe", "collect", "ship", "post", "deliver", "due", "late", "overdue", "chameleon",
        "hackulator", "clear-", "hack-", "business", "calculator", "controller", "stock", "today", "this week",
    ]
    private static let musicWords = [
        "song", "music", "playing", "listening", "lyric", "artist", "album", "track", "spotify", "band", "singer",
    ]
    private static let tennisWords = [
        "tennis", "pick", "bot", "match", "player", "accuracy", "superbru", "scout", "atp", "wta", "free game",
    ]

    private static func mentions(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "EEEE d MMMM yyyy, h:mm a"
        return formatter.string(from: date)
    }

    private static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    private static func status(_ raw: String) -> String {
        raw.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ").capitalized
    }

    static func orderFacts(_ summary: OrdersSummary, question: String, now: Date) -> [String] {
        let hide = AppSettings.shared.hideMoney
        var lines = [
            "The user runs two small businesses tracked in OrderTrack: \(summary.csName) (custom-colour controllers) " +
                "and \(summary.hackName) (calculators).",
            "Orders: \(summary.total) in total, \(summary.open) open (\(summary.openChameleon) \(summary.csName), " +
                "\(summary.openHackulator) \(summary.hackName)), \(summary.inProgress) in progress, " +
                "\(summary.dueThisWeek) due to ship within 7 days, \(summary.overdue) overdue, " +
                "\(summary.waitingToArrive) waiting for parts to arrive.",
        ]
        if !hide {
            lines.append(
                "Money: \(OrderTrackData.money(summary.revenueThisMonth)) taken this month " +
                    "(\(OrderTrackData.money(summary.revenueLastMonth)) last month), " +
                    "\(OrderTrackData.money(summary.toCollect)) still to collect, \(summary.overduePayments) payments overdue."
            )
        }
        if !summary.attention.isEmpty {
            lines.append("Needs attention:")
            for item in summary.attention.prefix(6) {
                lines.append("- \(item.title): \(hide ? item.privateSubtitle : item.subtitle)")
            }
        }
        // Orders for anyone named in the question first, then the newest.
        let named = summary.orders.filter { order in
            guard let first = order.customer.split(separator: " ").first?.lowercased(), first.count > 2 else { return false }
            return question.contains(first)
        }
        var shown = Array(named.prefix(6))
        for order in summary.orders where shown.count < 12 && !shown.contains(where: { $0.id == order.id }) {
            shown.append(order)
        }
        if !shown.isEmpty {
            lines.append("Orders, newest first:")
            for order in shown {
                var parts = [order.orderID, order.customer, order.businessName, order.item, status(order.status)]
                if !hide { parts.append(OrderTrackData.money(order.price)) }
                parts.append("ordered \(shortDate(order.createdAt))")
                lines.append("- " + parts.filter { !$0.isEmpty }.joined(separator: ", "))
            }
        }
        return lines
    }

    private static func musicFacts(_ notch: NotchViewModel) -> [String] {
        guard let track = notch.nowPlaying.track else { return ["Nothing is playing in Spotify."] }
        let state = track.isPlaying ? "Playing" : "Paused"
        var line = "\(state) in Spotify: \"\(track.title)\" by \(track.artist)"
        if !track.album.isEmpty { line += ", from the album \"\(track.album)\"" }
        return [line + "."]
    }

    static func tennisFacts(_ tennis: TennisBotSummary, now: Date) -> [String] {
        var lines: [String] = []
        if let picks = tennis.picks {
            var heading = "Latest picks from the user's tennis bot, for \(picks.competition)"
            if !picks.surface.isEmpty { heading += " (\(picks.surface))" }
            if let at = picks.submittedAt { heading += ", sent \(TennisBotData.ago(at, now: now))" }
            lines.append(heading + ":")
            for pick in picks.picks.prefix(12) {
                lines.append("- \(pick.winner) to beat \(pick.loser), \(pick.confidence)% sure")
            }
        } else {
            lines.append("The tennis bot has no picks yet.")
        }
        if let accuracy = tennis.accuracy {
            lines.append("Its picks have been right \(Int(accuracy.percent.rounded()))% of the time, over \(accuracy.predicted) graded picks.")
        }
        if let run = tennis.mainRun {
            lines.append("The bot (\(run.name)) last ran \(TennisBotData.ago(run.at, now: now)): \(run.state.rawValue).")
        }
        if let scout = tennis.scout, scout.open > 0 {
            lines.append("Its scout found \(scout.open) free games to join.")
        }
        return lines
    }
}
