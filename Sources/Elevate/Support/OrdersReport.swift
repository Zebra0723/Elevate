import Foundation

/// A plain-text dump of what Elevate reads from an OrderTrack data file.
enum OrdersReport {
    static func text(file: URL?, now: Date) -> String {
        let source = file ?? OrderTrackData.dataFile
        switch OrderTrackData.load(file: file, now: now) {
        case .notFound:
            return "No OrderTrack data at \(source.path)"
        case .failed(let reason):
            return "Couldn't read \(source.path): \(reason)"
        case .loaded(let summary):
            return lines(summary, now: now).joined(separator: "\n")
        }
    }

    static func lines(_ s: OrdersSummary, now: Date) -> [String] {
        let cal = Calendar.current
        func amount(_ value: Double) -> String { String(format: "%.2f", value) }
        var out = [
            "today \(OrderTrackData.dayString(now, cal))",
            "orders \(s.total), open \(s.open) (cs \(s.openChameleon), hack \(s.openHackulator)), in progress \(s.inProgress), shipped \(s.shipped)",
            "due this week \(s.dueThisWeek), overdue \(s.overdue), waiting to arrive \(s.waitingToArrive)",
            "to collect \(amount(s.toCollect)), collected \(amount(s.collected)), overdue payments \(s.overduePayments)",
            "revenue this month \(amount(s.revenueThisMonth)), last month \(amount(s.revenueLastMonth))",
            "comet \(s.cometEnabled ? "on" : "off")",
            "attention:",
        ]
        out += s.attention.map { "  [\($0.tone)] \($0.title) | \($0.subtitle)\($0.remind ? " | remind" : "")" }
        out.append("week:")
        out += s.week.map { "  \(OrderTrackData.dayString($0.date, cal)) ships \($0.ships) payments \($0.payments)" }
        out.append("recent:")
        out += s.recent.prefix(5).map { "  \($0.orderID) \($0.business.rawValue) \($0.customer) | \($0.item) | \(amount($0.price))\($0.fromComet ? " | comet" : "")" }
        return out
    }
}
