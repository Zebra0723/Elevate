import Foundation

// Reads OrderTrack's saved data (~/Library/Application Support/OrderTrack/
// ordertrack-data.json) and works out what its Home page shows: open orders,
// what is due, late payments, low stock and orders to confirm. The rules
// follow OrderTrack's own src/data.js and src/app.js so the numbers match.

/// OrderTrack's two businesses, by their ids in the data file.
enum OrderBusiness: String, Sendable {
    case cs
    case hack
}

/// One order, with just what the notch shows.
struct OrderInfo: Equatable, Identifiable, Sendable {
    let id: String
    let orderID: String
    let business: OrderBusiness
    let businessName: String
    let customer: String
    /// The colour for Chameleon, the donor calculator for Hackulator.
    let item: String
    let price: Double
    /// Hex colour of the shell (Chameleon only), like "#C8102E".
    let swatch: String?
    let fromComet: Bool
    let createdAt: Date
    let status: String
}

/// A line in "Needs attention".
struct OrderAttention: Equatable, Identifiable, Sendable {
    enum Tone: Sendable {
        case bad
        case warn
        case info
    }

    enum Kind: Sendable {
        case overdue
        case dueSoon
        case payment
        case stock
        case toConfirm
        case appClosed
    }

    let id: String
    let kind: Kind
    let tone: Tone
    let title: String
    let subtitle: String
    /// The subtitle without money amounts, for "Hide money amounts".
    let privateSubtitle: String
    let rank: Int
    /// Overdue or due today: worth one reminder pop-up a day.
    let remind: Bool
}

/// One day in the 7-day strip.
struct OrderDay: Equatable, Identifiable, Sendable {
    let date: Date
    let ships: Int
    let payments: Int

    var id: Date { date }
}

struct OrdersSummary: Equatable, Sendable {
    var csName = "Chameleon"
    var hackName = "Hackulator"
    var total = 0
    var open = 0
    var openChameleon = 0
    var openHackulator = 0
    var inProgress = 0
    var shipped = 0
    /// Open orders whose ship-by date is within 7 days, overdue ones included.
    var dueThisWeek = 0
    var overdue = 0
    var toCollect: Double = 0
    var collected: Double = 0
    var overduePayments = 0
    var revenueThisMonth: Double = 0
    var revenueLastMonth: Double = 0
    /// Confirmed or in progress, but the controller or calculator hasn't arrived.
    var waitingToArrive = 0
    var attention: [OrderAttention] = []
    var week: [OrderDay] = []
    /// Newest first, at most 20.
    var recent: [OrderInfo] = []
    /// Every order, newest first (for searching in Elevate Command).
    var orders: [OrderInfo] = []
    var cometEnabled = false

    func name(of business: OrderBusiness) -> String {
        business == .cs ? csName : hackName
    }
}

enum OrderTrackData {
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OrderTrack", isDirectory: true)
    }

    static var dataFile: URL { folder.appendingPathComponent("ordertrack-data.json") }
    static var backupFile: URL { folder.appendingPathComponent("ordertrack-data.backup.json") }

    enum LoadResult: Sendable {
        case notFound
        case failed(String)
        case loaded(OrdersSummary)
    }

    /// Reads and summarises the data file. Falls back to OrderTrack's backup
    /// copy if the main file can't be read, like OrderTrack does.
    static func load(file: URL? = nil, now: Date = Date()) -> LoadResult {
        let main = file ?? dataFile
        guard FileManager.default.fileExists(atPath: main.path) else { return .notFound }
        do {
            return .loaded(summary(from: try readRoot(main), now: now))
        } catch {
            if file == nil, let root = try? readRoot(backupFile) {
                return .loaded(summary(from: root, now: now))
            }
            return .failed(error.localizedDescription)
        }
    }

    static func readRoot(_ url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return root
    }

    // MARK: - Summary

    static func summary(from root: [String: Any], now: Date, calendar: Calendar = .current) -> OrdersSummary {
        let cal = calendar
        let settings = dict(root["settings"])
        let orders = array(root["orders"]).compactMap { $0 as? [String: Any] }
        let turn = TurnaroundSettings(dict(settings["turnaround"]))
        let today = cal.startOfDay(for: now)
        let todayString = dayString(now, cal)

        var out = OrdersSummary()
        let names = dict(settings["businessNames"])
        if names["cs"] != nil { out.csName = str(names["cs"]) }
        if names["hack"] != nil { out.hackName = str(names["hack"]) }
        out.cometEnabled = truthy(dict(settings["comet"])["enabled"])
        out.total = orders.count

        let isOpen = { (o: [String: Any]) -> Bool in
            let status = str(o["status"])
            return status != "delivered" && status != "cancelled"
        }
        let isLive = { (o: [String: Any]) -> Bool in str(o["status"]) != "cancelled" }
        let open = orders.filter(isOpen)
        let live = orders.filter(isLive)

        out.open = open.count
        out.openChameleon = open.filter { str($0["business"]) == "cs" }.count
        out.openHackulator = open.filter { str($0["business"]) == "hack" }.count
        out.inProgress = open.filter { str($0["status"]) == "in_progress" }.count
        out.shipped = open.filter { str($0["status"]) == "shipped" }.count

        // Turnaround: what is overdue, due soon or due this week.
        var items: [OrderAttention] = []
        for o in open {
            guard let t = turnaround(o, turn, today: today, cal) else { continue }
            if let left = t.daysLeft, left <= 7 {
                out.dueThisWeek += 1
                if t.state == .overdue { out.overdue += 1 }
            }
            let orderID = str(o["orderId"])
            let customer = str(o["customerName"])
            if t.state == .overdue, let left = t.daysLeft {
                let late = -left
                items.append(OrderAttention(
                    id: "overdue:\(key(o))",
                    kind: .overdue,
                    tone: .bad,
                    title: "\(orderID) is overdue by \(late) day\(late == 1 ? "" : "s")",
                    subtitle: "\(customer), was due \(shortDay(t.by, cal))",
                    privateSubtitle: "\(customer), was due \(shortDay(t.by, cal))",
                    rank: 0,
                    remind: true
                ))
            } else if t.state == .dueSoon, let left = t.daysLeft {
                let when = left == 0 ? "today" : "in \(left) day\(left == 1 ? "" : "s")"
                items.append(OrderAttention(
                    id: "due:\(key(o))",
                    kind: .dueSoon,
                    tone: .warn,
                    title: "\(orderID) is due \(when)",
                    subtitle: "\(customer), ship by \(shortDay(t.by, cal))",
                    privateSubtitle: "\(customer), ship by \(shortDay(t.by, cal))",
                    rank: 1,
                    remind: left == 0
                ))
            }
        }

        // Payments, over every order that isn't cancelled.
        for o in live {
            let payment = dict(o["payment"])
            if str(payment["method"]) == "finance" {
                for x in schedule(o, todayString: todayString, cal) {
                    if x.paid {
                        out.collected += x.amount
                        continue
                    }
                    out.toCollect += x.amount
                    if let due = x.due, due < today {
                        out.overduePayments += 1
                        let orderID = str(o["orderId"])
                        let customer = str(o["customerName"])
                        items.append(OrderAttention(
                            id: "payment:\(key(o)):\(x.number)",
                            kind: .payment,
                            tone: .bad,
                            title: "Payment \(x.number) for \(orderID) is overdue",
                            subtitle: "\(money(x.amount)) from \(customer), due \(shortDay(due, cal))",
                            privateSubtitle: "From \(customer), due \(shortDay(due, cal))",
                            rank: 0,
                            remind: true
                        ))
                    }
                }
            } else if truthy(payment["paid"]) {
                out.collected += num(o["price"])
            } else {
                out.toCollect += num(o["price"])
            }
        }

        // Stock that is low or out.
        for item in stockItems(settings) {
            guard let state = stockState(item) else { continue }
            let left = num(item.stock)
            items.append(OrderAttention(
                id: "stock:\(item.name)",
                kind: .stock,
                tone: state == .out ? .bad : .warn,
                title: state == .out ? "\(item.name) is out of stock" : "\(item.name) is running low",
                subtitle: "\(count(left)) left",
                privateSubtitle: "\(count(left)) left",
                rank: 2,
                remind: false
            ))
        }

        // Orders waiting to be confirmed.
        for business in [OrderBusiness.cs, .hack] {
            let n = orders.filter { str($0["business"]) == business.rawValue && str($0["status"]) == "pending" }.count
            guard n > 0 else { continue }
            items.append(OrderAttention(
                id: "confirm:\(business.rawValue)",
                kind: .toConfirm,
                tone: .info,
                title: "\(n) \(out.name(of: business)) order\(n == 1 ? "" : "s") to confirm",
                subtitle: "Waiting since they were created",
                privateSubtitle: "Waiting since they were created",
                rank: 3,
                remind: false
            ))
        }

        out.attention = items.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element)

        // The next 7 days: ship-by dates and finance payments.
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
        let end = cal.date(byAdding: .day, value: 7, to: today) ?? today
        var ships: [Date: Int] = [:]
        var payments: [Date: Int] = [:]
        for o in open {
            guard let t = turnaround(o, turn, today: today, cal), !t.shipped, t.by >= today, t.by < end else { continue }
            ships[cal.startOfDay(for: t.by), default: 0] += 1
        }
        for o in live where str(dict(o["payment"])["method"]) == "finance" {
            for x in schedule(o, todayString: todayString, cal) where !x.paid {
                guard let due = x.due, due >= today, due < end else { continue }
                payments[cal.startOfDay(for: due), default: 0] += 1
            }
        }
        out.week = days.map { OrderDay(date: $0, ships: ships[$0] ?? 0, payments: payments[$0] ?? 0) }

        out.waitingToArrive = open.filter {
            !truthy($0["receivedAt"]) && ["confirmed", "in_progress"].contains(str($0["status"]))
        }.count

        // Revenue by the month each order was created.
        if let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)),
           let lastMonthStart = cal.date(byAdding: .month, value: -1, to: monthStart) {
            for o in live {
                guard let created = date(ms: o["createdAt"]) else { continue }
                if created >= monthStart {
                    out.revenueThisMonth += num(o["price"])
                } else if created >= lastMonthStart {
                    out.revenueLastMonth += num(o["price"])
                }
            }
        }

        out.orders = orders
            .compactMap { o -> OrderInfo? in
                guard let created = date(ms: o["createdAt"]) else { return nil }
                let business: OrderBusiness = str(o["business"]) == "cs" ? .cs : .hack
                let swatch = str(o["swatch"])
                return OrderInfo(
                    id: key(o),
                    orderID: str(o["orderId"]),
                    business: business,
                    businessName: out.name(of: business),
                    customer: str(o["customerName"]),
                    item: business == .cs ? str(o["colourName"]) : str(o["donor"]),
                    price: num(o["price"]),
                    swatch: business == .cs && !swatch.isEmpty ? swatch : nil,
                    fromComet: str(o["source"]) == "comet",
                    createdAt: created,
                    status: str(o["status"])
                )
            }
            .sorted { $0.createdAt > $1.createdAt }
        out.recent = Array(out.orders.prefix(20))

        return out
    }

    // MARK: - Turnaround (OT.turnaround)

    struct TurnaroundSettings {
        var expressMin = 2.0
        var expressMax = 5.0
        var standardMin = 14.0
        var standardMax = 35.0
        var hackMax = 14.0
        var dueSoonDays = 2.0

        init(_ saved: [String: Any]) {
            func value(_ key: String, _ fallback: Double) -> Double {
                saved.keys.contains(key) ? OrderTrackData.num(saved[key]) : fallback
            }
            expressMin = value("expressMin", expressMin)
            expressMax = value("expressMax", expressMax)
            standardMin = value("standardMin", standardMin)
            standardMax = value("standardMax", standardMax)
            hackMax = value("hackMax", hackMax)
            dueSoonDays = value("dueSoonDays", dueSoonDays)
        }
    }

    enum TurnaroundState {
        case onTrack
        case dueSoon
        case overdue
        case onTime
        case late
        case cancelled
    }

    struct Turnaround {
        var by: Date
        var shipped: Bool
        var daysLeft: Int?
        var state: TurnaroundState
    }

    /// The ship-by date counts from the day the controller or calculator arrived.
    static func turnaround(_ o: [String: Any], _ turn: TurnaroundSettings, today: Date, _ cal: Calendar) -> Turnaround? {
        guard truthy(o["receivedAt"]), let received = noon(str(o["receivedAt"]), cal) else { return nil }
        let maxDays: Double
        if str(o["business"]) == "cs" {
            maxDays = str(o["delivery"]) == "express" ? turn.expressMax : turn.standardMax
        } else {
            maxDays = turn.hackMax
        }
        guard let by = cal.date(byAdding: .day, value: Int(maxDays), to: received) else { return nil }
        let dueDay = cal.startOfDay(for: by)

        if let shippedAt = shippedAt(o) {
            let onTime = cal.startOfDay(for: shippedAt) <= dueDay
            return Turnaround(by: by, shipped: true, daysLeft: nil, state: onTime ? .onTime : .late)
        }
        if str(o["status"]) == "cancelled" {
            return Turnaround(by: by, shipped: false, daysLeft: nil, state: .cancelled)
        }
        let left = cal.dateComponents([.day], from: today, to: dueDay).day ?? 0
        let state: TurnaroundState = left < 0 ? .overdue : Double(left) <= turn.dueSoonDays ? .dueSoon : .onTrack
        return Turnaround(by: by, shipped: false, daysLeft: left, state: state)
    }

    /// When the order first reached Shipped (or Delivered, if Shipped was skipped).
    static func shippedAt(_ o: [String: Any]) -> Date? {
        for entry in array(o["history"]) {
            let h = dict(entry)
            let status = str(h["status"])
            guard !truthy(h["note"]), status == "shipped" || status == "delivered" else { continue }
            return date(ms: h["at"])
        }
        return nil
    }

    // MARK: - Payments (OT.paymentSchedule)

    struct Instalment {
        let number: Int
        let due: Date?
        let amount: Double
        let paid: Bool
    }

    static func schedule(_ o: [String: Any], todayString: String, _ cal: Calendar) -> [Instalment] {
        let p = dict(o["payment"])
        guard str(p["method"]) == "finance" else { return [] }
        let count = min(max(1, Int(num(p["count"]).rounded())), 520)
        let total = Int((num(o["price"]) * 100).rounded())
        let base = Int((Double(total) / Double(count)).rounded(.down))
        let remainder = total - base * count
        let start = noon(truthy(p["start"]) ? str(p["start"]) : todayString, cal)
        let weekly = str(p["frequency"]) == "weekly"
        let paid = array(p["paid"])

        return (0..<count).map { i in
            var due: Date?
            if let start {
                due = weekly ? cal.date(byAdding: .day, value: 7 * i, to: start) : addMonths(start, i, cal)
            }
            return Instalment(
                number: i + 1,
                due: due,
                amount: Double(base + (i < remainder ? 1 : 0)) / 100,
                paid: i < paid.count && truthy(paid[i])
            )
        }
    }

    /// Same day of the month, n months on, clamped to the month's last day.
    static func addMonths(_ date: Date, _ months: Int, _ cal: Calendar) -> Date? {
        let parts = cal.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let first = cal.date(from: DateComponents(year: year, month: month + months, day: 1, hour: 12)),
              let length = cal.range(of: .day, in: .month, for: first)?.count else { return nil }
        let target = cal.dateComponents([.year, .month], from: first)
        return cal.date(from: DateComponents(year: target.year, month: target.month, day: min(day, length), hour: 12))
    }

    // MARK: - Stock (OT.shellItems, OT.lowStock)

    struct StockItem {
        let name: String
        let stock: Any?
        let lowAt: Any?
    }

    enum StockState {
        case low
        case out
    }

    static func stockItems(_ settings: [String: Any]) -> [StockItem] {
        var items: [StockItem] = []
        for entry in array(dict(settings["cs"])["colours"]) {
            let colour = dict(entry)
            for (variant, label) in [("standard", "non express"), ("express", "express")] {
                let v = dict(colour[variant])
                guard truthy(colour[variant]), truthy(v["available"]) else { continue }
                items.append(StockItem(name: "\(str(colour["name"])), \(label)", stock: v["stock"], lowAt: v["lowAt"]))
            }
        }
        for entry in array(settings["parts"]) {
            let part = dict(entry)
            items.append(StockItem(name: str(part["name"]), stock: part["stock"], lowAt: part["lowAt"]))
        }
        return items
    }

    /// nil when stock isn't tracked or is fine.
    static func stockState(_ item: StockItem) -> StockState? {
        guard !isNull(item.stock) else { return nil }
        let stock = num(item.stock)
        if stock <= 0 { return .out }
        let lowAt = isNull(item.lowAt) ? 2 : num(item.lowAt)
        return stock <= lowAt ? .low : nil
    }

    // MARK: - Formatting

    static func money(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.numberStyle = .currency
        formatter.currencyCode = "GBP"
        let rounded = (value * 100).rounded() / 100
        let whole = rounded == rounded.rounded()
        formatter.minimumFractionDigits = whole ? 0 : 2
        formatter.maximumFractionDigits = whole ? 0 : 2
        return formatter.string(from: NSNumber(value: rounded)) ?? "£\(rounded)"
    }

    /// Money for the stat tiles: "£1,240", or "£12.3k" from ten thousand.
    static func shortMoney(_ value: Double) -> String {
        guard abs(value) >= 10_000 else { return money(value.rounded()) }
        return String(format: "£%.1fk", value / 1000)
    }

    static func shortDay(_ date: Date, _ cal: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = cal
        formatter.timeZone = cal.timeZone
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    static func dayString(_ date: Date, _ cal: Calendar) -> String {
        let parts = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    private static func count(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    // MARK: - JSON helpers (lenient, like OrderTrack's own num())

    static func isNull(_ value: Any?) -> Bool {
        guard let value else { return true }
        return value is NSNull
    }

    static func num(_ value: Any?) -> Double {
        guard let value, !(value is NSNull) else { return 0 }
        switch value {
        case let number as NSNumber:
            return number.doubleValue.isFinite ? number.doubleValue : 0
        case let string as String:
            // Like parseFloat: the number at the start of the text.
            let scanner = Scanner(string: string.trimmingCharacters(in: .whitespacesAndNewlines))
            return scanner.scanDouble() ?? 0
        default:
            return 0
        }
    }

    static func str(_ value: Any?) -> String {
        guard let value else { return "" }
        switch value {
        case let string as String: return string
        case let number as NSNumber: return number.stringValue
        default: return ""
        }
    }

    /// JavaScript truthiness for JSON values.
    static func truthy(_ value: Any?) -> Bool {
        guard let value, !(value is NSNull) else { return false }
        switch value {
        case let string as String: return !string.isEmpty
        case let number as NSNumber: return number.doubleValue != 0 && !number.doubleValue.isNaN
        default: return true
        }
    }

    static func dict(_ value: Any?) -> [String: Any] { value as? [String: Any] ?? [:] }
    static func array(_ value: Any?) -> [Any] { value as? [Any] ?? [] }

    static func date(ms value: Any?) -> Date? {
        guard let number = value as? NSNumber, number.doubleValue != 0 else { return nil }
        return Date(timeIntervalSince1970: number.doubleValue / 1000)
    }

    /// "2026-12-02" at midday, local time (how OrderTrack reads its dates).
    static func noon(_ text: String, _ cal: Calendar) -> Date? {
        let parts = text.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    private static func key(_ o: [String: Any]) -> String {
        let id = str(o["id"])
        return id.isEmpty ? str(o["orderId"]) : id
    }
}
