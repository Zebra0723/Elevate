import AppKit
import SwiftUI

/// One row in Elevate Command.
struct CommandItem: Identifiable {
    enum Kind: String {
        case app = "Application"
        case action = "Elevate"
        case order = "Order"
        case calculator = "Calculator"
        case web = "Web"
        case ai = "Apple Intelligence"
        case todo = "To-Do"
    }

    enum Icon {
        case app(URL)
        case symbol(String, Color)
        /// A symbol on Apple Intelligence's colours.
        case intelligence(String)
    }

    let id: String
    let title: String
    let subtitle: String
    let icon: Icon
    let kind: Kind
    /// Extra words it answers to.
    var keywords: [String] = []
    /// Whether to close Elevate Command after running it.
    var closes = true
    var score: Double = 0
    /// Overrides what Return is called ("Add").
    var customVerb: String?
    let run: @MainActor () -> Void

    /// What pressing Return does, for the footer.
    var verb: String {
        if let customVerb { return customVerb }
        switch kind {
        case .app: return "Open"
        case .action: return "Run"
        case .order: return "Open in OrderTrack"
        case .calculator: return "Copy"
        case .web: return "Search"
        case .ai: return "Ask"
        case .todo: return "Open"
        }
    }
}

/// Forgiving matching: "saf" finds Safari, "vsc" finds Visual Studio Code,
/// "ordtr" finds OrderTrack.
enum Fuzzy {
    /// Contains, initials, word start, prefix or exact, rather than just
    /// the letters in order somewhere.
    static let strong: Double = 50

    /// 0 for no match; higher is better.
    static func score(_ query: String, _ text: String) -> Double {
        let q = normalize(query)
        let t = normalize(text)
        guard !q.isEmpty, !t.isEmpty else { return 0 }
        if t == q { return 100 }
        if t.hasPrefix(q) { return 90 - min(Double(t.count - q.count) * 0.2, 8) }
        let words = t.split { $0 == " " || $0 == "-" || $0 == "." || $0 == "_" || $0 == "·" }
        if words.contains(where: { $0.hasPrefix(q) }) { return 76 }
        let initials = String(words.compactMap(\.first))
        if q.count >= 2, initials.hasPrefix(q) { return 72 }
        if t.contains(q) { return 58 }
        // Every letter in order, with gaps.
        var rest = Substring(t)
        for character in q {
            guard let found = rest.firstIndex(of: character) else { return 0 }
            rest = rest[rest.index(after: found)...]
        }
        return max(20, 36 - Double(t.count) * 0.3)
    }

    static func best(_ query: String, title: String, keywords: [String]) -> Double {
        let main = score(query, title)
        let extra = keywords.map { score(query, $0) * 0.9 }.max() ?? 0
        return max(main, extra)
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }
}

/// Sums typed into Elevate Command: "12*7+3", "250 / 4", "2^10", "15% * 80",
/// "(3 + 4) x 2". Only numbers and operators, so nothing is ever run.
enum Calculator {
    private static let allowed = Set("0123456789.,+-*/x×÷^%() ")

    static func evaluate(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard trimmed.contains(where: \.isNumber),
              trimmed.contains(where: { "+-*/x×÷^%".contains($0) }),
              trimmed.allSatisfy({ allowed.contains($0) }) else { return nil }
        var parser = Parser(text: trimmed
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "x", with: "*")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: " ", with: ""))
        guard let value = parser.expression(), parser.atEnd, value.isFinite else { return nil }
        return value
    }

    /// "87", "3.333333333", "1,250,000".
    static func format(_ value: Double, grouped: Bool = true) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = grouped
        formatter.maximumFractionDigits = 10
        formatter.locale = Locale(identifier: "en_GB")
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private struct Parser {
        let characters: [Character]
        var position = 0

        init(text: String) {
            characters = Array(text)
        }

        var atEnd: Bool { position == characters.count }

        private var current: Character? {
            position < characters.count ? characters[position] : nil
        }

        // expression = term (("+" | "-") term)*
        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while let op = current, op == "+" || op == "-" {
                position += 1
                guard let right = term() else { return nil }
                value = op == "+" ? value + right : value - right
            }
            return value
        }

        // term = power (("*" | "/") power)*
        mutating func term() -> Double? {
            guard var value = power() else { return nil }
            while let op = current, op == "*" || op == "/" {
                position += 1
                guard let right = power() else { return nil }
                value = op == "*" ? value * right : value / right
            }
            return value
        }

        // power = unary ("^" power)?
        mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            if current == "^" {
                position += 1
                guard let exponent = power() else { return nil }
                return pow(base, exponent)
            }
            return base
        }

        // unary = ("-" | "+") unary | percent
        mutating func unary() -> Double? {
            if current == "-" {
                position += 1
                return unary().map { -$0 }
            }
            if current == "+" {
                position += 1
                return unary()
            }
            return percent()
        }

        // percent = primary "%"*
        mutating func percent() -> Double? {
            guard var value = primary() else { return nil }
            while current == "%" {
                position += 1
                value /= 100
            }
            return value
        }

        // primary = number | "(" expression ")"
        mutating func primary() -> Double? {
            if current == "(" {
                position += 1
                guard let value = expression(), current == ")" else { return nil }
                position += 1
                return value
            }
            let start = position
            while let c = current, c.isNumber || c == "." {
                position += 1
            }
            guard position > start else { return nil }
            return Double(String(characters[start..<position]))
        }
    }
}

/// The apps on this Mac.
enum AppIndex {
    struct App: Sendable {
        let name: String
        let url: URL
        let bundleID: String?
    }

    nonisolated static func scan() -> [App] {
        let manager = FileManager.default
        let home = manager.homeDirectoryForCurrentUser.path
        let folders = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            home + "/Applications",
            "/System/Library/CoreServices/Applications",
        ]
        var apps: [App] = []
        var seen = Set<String>()

        func add(_ url: URL) {
            let id = Bundle(url: url)?.bundleIdentifier
            let key = id ?? url.path
            guard !seen.contains(key) else { return }
            seen.insert(key)
            var name = manager.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            apps.append(App(name: name, url: url, bundleID: id))
        }

        for folder in folders {
            guard let names = try? manager.contentsOfDirectory(atPath: folder) else { continue }
            for name in names.sorted() {
                let url = URL(fileURLWithPath: folder).appendingPathComponent(name)
                if name.hasSuffix(".app") {
                    add(url)
                } else if !name.hasPrefix("."), folder == "/Applications",
                          let inner = try? manager.contentsOfDirectory(atPath: url.path) {
                    // Suites in a folder, like "Microsoft Office".
                    for innerName in inner.sorted() where innerName.hasSuffix(".app") {
                        add(url.appendingPathComponent(innerName))
                    }
                }
            }
        }
        add(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
        return apps
    }
}
