import Foundation

/// What a typed to-do means: "Call mum tomorrow 5pm !! #Family every week".
struct TodoParse: Equatable {
    var title: String
    var due: Date?
    var hasTime = false
    var priority: TodoPriority = .none
    var listName: String?
    var repeats: TodoRepeat?

    /// Something besides the title was understood (a date, !, #list…).
    var understoodSomething: Bool {
        due != nil || priority != .none || listName != nil || repeats != nil
    }
}

/// Reads dates, times, !priority, #lists and repeats out of a to-do as
/// it's typed, in British style (20/12 is 20 December). Everything it
/// understands is taken out of the title.
enum TodoParser {
    // A long function full of closures; it's quick enough unoptimised and
    // keeps release builds from spending ages on it.
    @_optimize(none)
    static func parse(_ text: String, now: Date = Date(), calendar base: Calendar = .current) -> TodoParse {
        var calendar = base
        calendar.firstWeekday = 2 // weeks start on Monday
        let original = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var work = Work(text: " " + original + " ")
        let today = calendar.startOfDay(for: now)

        var result = TodoParse(title: original)
        var day: Date?
        var dayGuessed = false
        var time: (hour: Int, minute: Int)?
        var defaultTime: (hour: Int, minute: Int)?
        var exact: Date?
        var repeatWeekday: Int?

        // "remind me to …", "todo: …"
        _ = work.take(#"^\s*(?:remind me to|remember to|don'?t forget to|to-?do:?|to do:|task:)\s+"#) { _ in true }

        // Priority: !, !!, !!!, !high, p1
        if let level = work.take(#"(?:^|\s)(!{1,3})(?=\s|$)"#, { $0[1].count }) {
            result.priority = TodoPriority(rawValue: level) ?? .none
        } else if let word = work.take(#"(?:^|\s)!(high|hi|urgent|medium|med|low|lo)\b"#, { $0[1].lowercased() }) {
            result.priority = word.hasPrefix("h") || word == "urgent" ? .high : word.hasPrefix("m") ? .medium : .low
        } else if let level = work.take(#"(?:^|\s)p([1-3])(?=\s|$)"#, { Int($0[1]) }) {
            result.priority = TodoPriority(rawValue: 4 - level) ?? .none
        }

        // List: #Family
        if let name = work.take(#"(?:^|\s)#(\p{L}[\p{L}\p{N}_\-]*)"#, { $0[1] }) {
            result.listName = name.prefix(1).uppercased() + name.dropFirst()
        }

        // Repeats
        if let rule = work.take(#"\b(?:every|each)\s+(\d+|other)\s+(day|week|month|year)s?\b"#, { g -> TodoRepeat? in
            let n = g[1].lowercased() == "other" ? 2 : Int(g[1]) ?? 1
            guard n >= 1, n <= 365, let unit = repeatUnit(g[2]) else { return nil }
            return TodoRepeat(unit: unit, every: n)
        }) {
            result.repeats = rule
        } else if let part = work.take(#"\b(?:every|each)\s+(?:weekday|work\s?day|working\s+day)s?(?:\s+(morning|afternoon|evening|night))?\b"#, { $0[1].lowercased() }) {
            result.repeats = TodoRepeat(unit: .weekday)
            if !part.isEmpty { defaultTime = partOfDay(part) }
        } else if case let (weekday, part)? = work.take(#"\b(?:every|each)\s+("# + weekdayNames + "|" + weekdayShort + #")s?(?:\s+(morning|afternoon|evening|night))?\b"#, { g -> (Int, String)? in
            guard let index = weekdayIndex(g[1]) else { return nil }
            return (index, g[2].lowercased())
        }) {
            result.repeats = TodoRepeat(unit: .week)
            repeatWeekday = weekday
            if !part.isEmpty { defaultTime = partOfDay(part) }
        } else if let word = work.take(#"\b(?:every|each)\s+(day|week|month|year|morning|afternoon|evening|night)\b"#, { $0[1].lowercased() }) {
            if let unit = repeatUnit(word) {
                result.repeats = TodoRepeat(unit: unit)
            } else {
                result.repeats = TodoRepeat(unit: .day)
                defaultTime = partOfDay(word)
            }
        } else if let word = work.take(#"\b(daily|weekly|fortnightly|monthly|yearly|annually)\b"#, { $0[1].lowercased() }) {
            switch word {
            case "daily": result.repeats = TodoRepeat(unit: .day)
            case "weekly": result.repeats = TodoRepeat(unit: .week)
            case "fortnightly": result.repeats = TodoRepeat(unit: .week, every: 2)
            case "monthly": result.repeats = TodoRepeat(unit: .month)
            default: result.repeats = TodoRepeat(unit: .year)
            }
        }

        // Dates written out: 20 Dec, 20th of December 2027, Dec 20, 20/12, the 20th
        let lead = #"\b(?:(?:on|by|due|before|for|until|till)\s+)?"#
        func dated(_ dayNumber: Int, _ month: Int, _ year: Int?) -> Date? {
            guard (1...31).contains(dayNumber), (1...12).contains(month) else { return nil }
            var parts = DateComponents()
            parts.year = year ?? calendar.component(.year, from: today)
            parts.month = month
            parts.day = dayNumber
            guard let date = calendar.date(from: parts),
                  calendar.component(.day, from: date) == dayNumber,
                  calendar.component(.month, from: date) == month else { return nil }
            if year == nil, date < today {
                return calendar.date(byAdding: .year, value: 1, to: date)
            }
            return date
        }
        func year(_ text: String) -> Int? {
            guard let value = Int(text) else { return nil }
            return value < 100 ? 2000 + value : value
        }

        if let date = work.take(lead + #"(?:the\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?"# + monthNames + #"(?:\s+(\d{4}))?\b"#, { g in
            dated(Int(g[1]) ?? 0, monthNumber(g[2]), year(g[3]))
        }) {
            day = date
        } else if let date = work.take(lead + monthNames + #"\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?\b"#, { g in
            dated(Int(g[2]) ?? 0, monthNumber(g[1]), year(g[3]))
        }) {
            day = date
        } else if let date = work.take(lead + #"(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?\b"#, { g in
            dated(Int(g[1]) ?? 0, Int(g[2]) ?? 0, year(g[3]))
        }) {
            day = date
        } else if let date = work.take(#"(?:\b(?:on|by|due|before|for|until|till)\s+(?:the\s+)?|\bthe\s+)(\d{1,2})(?:st|nd|rd|th)\b(?!\s+(?:time|times|place|go|try|attempt|round|floor|grade|year|century))"#, { g -> Date? in
            guard let n = Int(g[1]), (1...31).contains(n) else { return nil }
            let month = calendar.component(.month, from: today)
            let thisYear = calendar.component(.year, from: today)
            if let date = dated(n, month, thisYear), date >= today { return date }
            let next = calendar.date(byAdding: .month, value: 1, to: today) ?? today
            return dated(n, calendar.component(.month, from: next), calendar.component(.year, from: next))
        }) {
            day = date
        }

        // Relative days
        if day == nil {
            if let offset = work.take(lead + #"(?:the\s+)?day\s+after\s+tomorrow\b"#, { _ in 2 }) {
                day = calendar.date(byAdding: .day, value: offset, to: today)
            } else if case let (word, part)? = work.take(#"\b(?:(?:by|due|for|until|till)\s+)?(today|tonight|tomorrow|tmrw|tmr|tomoz|2moro|2morrow)(?:\s+(morning|afternoon|evening|night))?\b"#, { ($0[1].lowercased(), $0[2].lowercased()) }) {
                if word == "today" {
                    day = today
                } else if word == "tonight" {
                    day = today
                    defaultTime = (20, 0)
                } else {
                    day = calendar.date(byAdding: .day, value: 1, to: today)
                }
                if !part.isEmpty { defaultTime = partOfDay(part) }
            } else if let minutes = work.take(#"\bin\s+half\s+an?\s+hour\b"#, { _ in 30 }) {
                exact = now.addingTimeInterval(Double(minutes) * 60)
            } else if case let (count, unit)? = work.take(#"\bin\s+("# + countWords + #")\s+(minute|min|hour|hr|day|week|fortnight|month|year)s?\b"#, { g -> (Int, String)? in
                guard let n = number(g[1]), n > 0, n <= 1000 else { return nil }
                return (n, g[2].lowercased())
            }) {
                switch unit {
                case "minute", "min": exact = now.addingTimeInterval(Double(count) * 60)
                case "hour", "hr": exact = now.addingTimeInterval(Double(count) * 3600)
                case "day": day = calendar.date(byAdding: .day, value: count, to: today)
                case "week": day = calendar.date(byAdding: .day, value: 7 * count, to: today)
                case "fortnight": day = calendar.date(byAdding: .day, value: 14 * count, to: today)
                case "month": day = calendar.date(byAdding: .month, value: count, to: today)
                default: day = calendar.date(byAdding: .year, value: count, to: today)
                }
            } else if work.take(lead + #"next\s+week\b"#, { _ in true }) != nil {
                day = startOfWeek(today, calendar: calendar, weeksAhead: 1)
            } else if work.take(lead + #"(?:the\s+)?(?:end\s+of\s+(?:the\s+)?week|eow)\b"#, { _ in true }) != nil {
                day = upcoming(4, from: today, includingToday: true, calendar: calendar)
            } else if work.take(lead + #"(?:the\s+)?(?:end\s+of\s+(?:the\s+)?month|eom)\b"#, { _ in true }) != nil {
                if let range = calendar.range(of: .day, in: .month, for: today) {
                    day = calendar.date(byAdding: .day, value: range.count - calendar.component(.day, from: today), to: today)
                }
            } else if work.take(lead + #"next\s+month\b"#, { _ in true }) != nil {
                let next = calendar.date(byAdding: .month, value: 1, to: today) ?? today
                day = calendar.date(from: calendar.dateComponents([.year, .month], from: next))
            } else if let which = work.take(#"\b(?:(?:at|on|by|over)\s+the\s+|(this|next)\s+)?weekend\b"#, { $0[1].lowercased() }) {
                day = which == "next"
                    ? calendar.date(byAdding: .day, value: 5, to: startOfWeek(today, calendar: calendar, weeksAhead: 1))
                    : upcoming(5, from: today, includingToday: true, calendar: calendar).map { saturday in
                        // Already Sunday: today counts as the weekend.
                        calendar.component(.weekday, from: today) == 1 ? today : saturday
                    }
            } else if case let (which, weekday, part)? = work.take(lead + #"(?:(this|next|coming)\s+)?("# + weekdayNames + #")(?:\s+(morning|afternoon|evening|night))?\b"#, { g -> (String, Int, String)? in
                guard let index = weekdayIndex(g[2]) else { return nil }
                return (g[1].lowercased(), index, g[3].lowercased())
            }) {
                day = weekdayDate(weekday, which: which, today: today, calendar: calendar)
                if !part.isEmpty { defaultTime = partOfDay(part) }
            } else if case let (which, weekday)? = work.take(#"\b(?:(?:on|by|due|before|for)\s+(?:(this|next|coming)\s+)?|(this|next|coming)\s+)("# + weekdayShort + #")\b"#, { g -> (String, Int)? in
                guard let index = weekdayIndex(g[3]) else { return nil }
                return ((g[1].isEmpty ? g[2] : g[1]).lowercased(), index)
            }) {
                day = weekdayDate(weekday, which: which, today: today, calendar: calendar)
            }
        }
        if day == nil, exact == nil, let repeatWeekday {
            day = upcoming(repeatWeekday, from: today, includingToday: true, calendar: calendar)
            dayGuessed = true
        }

        // Times: 5pm, 5:30pm, 17:30, 7.30pm, at 5, noon, this evening
        let timeLead = #"(?:\b(?:at|by|from)\s+|@\s*|\b)"#
        let timeEnd = #"(?=\s|$|[,;.!?)])"#
        if exact == nil {
            if let found = work.take(timeLead + #"(\d{1,2}):(\d{2})\s*(am|pm|a\.m\.|p\.m\.)?"# + timeEnd, { g -> (hour: Int, minute: Int)? in
                guard let found = clock(Int(g[1]), Int(g[2]), g[3]) else { return nil }
                // "3:30" with no am or pm is the afternoon, like "at 3"; "03:30" isn't.
                if g[3].isEmpty, !g[1].hasPrefix("0"), (1...7).contains(found.hour) {
                    return (found.hour + 12, found.minute)
                }
                return found
            }) {
                time = found
            } else if let found = work.take(timeLead + #"(\d{1,2})\.(\d{2})\s*(am|pm|a\.m\.|p\.m\.)"# + timeEnd, { g in
                clock(Int(g[1]), Int(g[2]), g[3])
            }) {
                time = found
            } else if let found = work.take(timeLead + #"(\d{1,2})\s*(am|pm|a\.m\.|p\.m\.)"# + timeEnd, { g in
                clock(Int(g[1]), 0, g[2])
            }) {
                time = found
            } else if let found = work.take(#"(?:\bat\s+|@\s*)(\d{1,2})"# + timeEnd, { g -> (hour: Int, minute: Int)? in
                guard let hour = Int(g[1]), hour <= 23 else { return nil }
                // "at 5" means 5 pm; "at 9" means 9 am.
                if (1...7).contains(hour) { return (hour + 12, 0) }
                return (hour, 0)
            }) {
                time = found
            } else if let word = work.take(#"\b(?:(?:at|by|around)\s+)?(noon|midday|midnight|lunchtime|lunch\s+time)\b"#, { $0[1].lowercased() }) {
                time = word == "midnight" ? (23, 59) : (12, 0)
            } else if let word = work.take(#"\b(?:in\s+the\s+|this\s+)(morning|afternoon|evening|night)\b"#, { $0[1].lowercased() }) {
                defaultTime = partOfDay(word)
                if day == nil { day = today }
            }
        }

        // Put it together.
        if let exact {
            result.due = minuteOf(exact, calendar: calendar)
            result.hasTime = true
        } else {
            let clockTime = time ?? defaultTime
            if day == nil, clockTime != nil || result.repeats != nil {
                day = today
                dayGuessed = true
            }
            if var day {
                if let clockTime {
                    var due = at(day, clockTime, calendar: calendar)
                    // "at 9" when it's already past 9: the next one.
                    if dayGuessed, due <= now {
                        day = result.repeats?.next(after: day, calendar: calendar)
                            ?? calendar.date(byAdding: .day, value: 1, to: day) ?? day
                        due = at(day, clockTime, calendar: calendar)
                    }
                    result.due = due
                    result.hasTime = true
                } else {
                    result.due = day
                }
            }
        }

        result.title = tidy(work.text)
        if result.title.isEmpty {
            return TodoParse(title: original)
        }
        return result
    }

    // MARK: - Pieces

    private static let monthNames =
        #"(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"#
    private static let weekdayNames = #"monday|tuesday|wednesday|thursday|friday|saturday|sunday"#
    private static let weekdayShort = #"mon|tues|tue|weds|wed|thurs|thur|thu|fri|sat|sun"#
    private static let countWords =
        #"\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|(?:a\s+)?couple(?:\s+of)?|(?:a\s+)?few"#

    private static func monthNumber(_ text: String) -> Int {
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        return (months.firstIndex(of: String(text.lowercased().prefix(3))) ?? -1) + 1
    }

    /// Monday is 0, Sunday 6.
    private static func weekdayIndex(_ text: String) -> Int? {
        let starts = ["mo", "tu", "we", "th", "fr", "sa", "su"]
        return starts.firstIndex(of: String(text.lowercased().prefix(2)))
    }

    private static func repeatUnit(_ text: String) -> TodoRepeat.Unit? {
        switch text.lowercased() {
        case "day": return .day
        case "week": return .week
        case "month": return .month
        case "year": return .year
        default: return nil
        }
    }

    private static func partOfDay(_ word: String) -> (hour: Int, minute: Int) {
        switch word {
        case "morning": return (9, 0)
        case "afternoon": return (14, 0)
        case "evening": return (18, 0)
        default: return (20, 0)
        }
    }

    private static func number(_ text: String) -> Int? {
        let word = text.lowercased().replacingOccurrences(of: "  ", with: " ")
        if let value = Int(word) { return value }
        if word.contains("couple") { return 2 }
        if word.contains("few") { return 3 }
        let words = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
                     "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
        return words[word]
    }

    /// 5 pm, 17:30, 12 am.
    private static func clock(_ hour: Int?, _ minute: Int?, _ meridiem: String) -> (hour: Int, minute: Int)? {
        guard var hour, let minute, (0...59).contains(minute) else { return nil }
        let marker = meridiem.lowercased().replacingOccurrences(of: ".", with: "")
        if marker.isEmpty {
            guard (0...23).contains(hour) else { return nil }
        } else {
            guard (1...12).contains(hour) else { return nil }
            if marker == "pm", hour < 12 { hour += 12 }
            if marker == "am", hour == 12 { hour = 0 }
        }
        return (hour, minute)
    }

    private static func at(_ day: Date, _ time: (hour: Int, minute: Int), calendar: Calendar) -> Date {
        calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day) ?? day
    }

    private static func minuteOf(_ date: Date, calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)) ?? date
    }

    /// Monday of this week (0) or a later one.
    private static func startOfWeek(_ today: Date, calendar: Calendar, weeksAhead: Int) -> Date {
        let monday = calendar.date(byAdding: .day, value: -mondayIndex(today, calendar: calendar), to: today) ?? today
        return calendar.date(byAdding: .day, value: 7 * weeksAhead, to: monday) ?? monday
    }

    private static func mondayIndex(_ date: Date, calendar: Calendar) -> Int {
        // Calendar weekdays run Sunday 1 to Saturday 7.
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    /// The next `weekday` (Monday 0), today included or not.
    private static func upcoming(_ weekday: Int, from today: Date, includingToday: Bool, calendar: Calendar) -> Date? {
        var days = (weekday - mondayIndex(today, calendar: calendar) + 7) % 7
        if days == 0, !includingToday { days = 7 }
        return calendar.date(byAdding: .day, value: days, to: today)
    }

    /// "friday" is the next Friday after today, "this friday" may be today,
    /// and "next friday" is the Friday of next week.
    private static func weekdayDate(_ weekday: Int, which: String, today: Date, calendar: Calendar) -> Date? {
        switch which {
        case "next":
            return calendar.date(byAdding: .day, value: weekday, to: startOfWeek(today, calendar: calendar, weeksAhead: 1))
        case "this", "coming":
            return upcoming(weekday, from: today, includingToday: true, calendar: calendar)
        default:
            return upcoming(weekday, from: today, includingToday: false, calendar: calendar)
        }
    }

    /// The words left over, without dangling "on", "at" and stray punctuation.
    private static func tidy(_ text: String) -> String {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let dangling: Set<String> = ["on", "at", "by", "due", "for", "before", "this", "next", "every", "in", "from", "until", "till", "@"]
        let punctuation = CharacterSet(charactersIn: ",;:-–—")
        while let last = words.last, dangling.contains(last.lowercased()) || last.trimmingCharacters(in: punctuation).isEmpty {
            words.removeLast()
        }
        while let first = words.first, first.trimmingCharacters(in: punctuation).isEmpty {
            words.removeFirst()
        }
        var title = words.joined(separator: " ")
        while let last = title.last, ",;:-–—".contains(last) { title.removeLast() }
        title = title.trimmingCharacters(in: .whitespaces)
        // "call mum" → "Call mum", but leave "iPhone" and "eBay" alone.
        if let firstWord = title.split(separator: " ").first, firstWord == firstWord.lowercased(),
           let first = title.first, first.isLowercase {
            title = first.uppercased() + title.dropFirst()
        }
        return title
    }
}

/// The text being read, with each understood phrase cut out of it.
private struct Work {
    var text: String

    /// Finds `pattern` (ignoring case); if `read` makes sense of what it
    /// found, removes it from the text and returns that. Group 0 is the
    /// whole match; groups that didn't take part are "".
    mutating func take<T>(_ pattern: String, _ read: ([String]) -> T?) -> T? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var groups: [String] = []
            for index in 0..<match.numberOfRanges {
                let range = match.range(at: index)
                groups.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
            if let value = read(groups) {
                text = ns.replacingCharacters(in: match.range, with: " ")
                return value
            }
        }
        return nil
    }
}
