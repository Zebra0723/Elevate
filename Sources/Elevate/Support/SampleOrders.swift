import Foundation

/// Made-up OrderTrack data, shaped exactly like ordertrack-data.json, for
/// snapshots, the Customise preview and checking the summary maths in CI.
enum SampleOrders {
    typealias JSON = [String: Any]

    /// The sample's own JSON, with dates set around `now`.
    static func jsonData(now: Date = Date(), calendar: Calendar = .current) -> Data {
        (try? JSONSerialization.data(withJSONObject: root(now: now, calendar: calendar), options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    /// Goes through JSON and back so it reads exactly like the real file.
    static func summary(now: Date = Date(), calendar: Calendar = .current) -> OrdersSummary {
        let data = jsonData(now: now, calendar: calendar)
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return OrderTrackData.summary(from: root, now: now, calendar: calendar)
    }

    static func root(now: Date, calendar cal: Calendar) -> JSON {
        func day(_ offset: Int) -> String {
            OrderTrackData.dayString(cal.date(byAdding: .day, value: offset, to: now) ?? now, cal)
        }
        func ms(daysAgo: Double) -> Double {
            ((now.timeIntervalSince1970 - daysAgo * 86_400) * 1000).rounded()
        }
        func history(_ statuses: [(String, Double)], note: String? = nil) -> [JSON] {
            var entries: [JSON] = statuses.map { status -> JSON in
                ["status": status.0, "at": ms(daysAgo: status.1), "email": "none"]
            }
            if let note, let first = statuses.first {
                let entry: JSON = ["status": first.0, "at": ms(daysAgo: first.1) + 1, "email": "none", "note": note]
                entries.insert(entry, at: 1)
            }
            return entries
        }
        let lastMonth = cal.component(.day, from: now) + 3

        var orders: [JSON] = []
        orders.append([
            "id": "s1", "business": "cs", "orderId": "CLEAR-014", "serial": "CS00000014",
            "customerName": "Maya Patel", "colourName": "Scarlet", "swatch": "#C8102E", "model": "BDM-040",
            "delivery": "express", "price": 37, "status": "in_progress",
            "createdAt": ms(daysAgo: 9), "receivedAt": day(-6),
            "payment": ["method": "upfront", "paid": true] as JSON,
            "history": history([("pending", 9), ("confirmed", 8), ("in_progress", 5)]),
        ])
        orders.append([
            "id": "s2", "business": "cs", "orderId": "CLEAR-015", "serial": "CS00000015",
            "customerName": "Leo Grant", "colourName": "Dragon", "swatch": "#B8452A", "model": "BDM-050",
            "delivery": "express", "price": 44, "status": "confirmed",
            "createdAt": ms(daysAgo: 7), "receivedAt": day(-5),
            "payment": ["method": "upfront", "paid": false] as JSON,
            "history": history([("pending", 7), ("confirmed", 6)]),
        ])
        orders.append([
            "id": "s3", "business": "hack", "orderId": "HACK-006", "serial": "HC00000006",
            "customerName": "Sam Okafor", "donor": "TI-84 Plus", "price": 33, "status": "in_progress",
            "createdAt": ms(daysAgo: 12), "receivedAt": day(-10),
            "payment": ["method": "upfront", "paid": true] as JSON,
            "history": history([("pending", 12), ("in_progress", 9)]),
        ])
        orders.append([
            "id": "s4", "business": "cs", "orderId": "CLEAR-016", "serial": "CS00000016",
            "customerName": "Ava Chen", "colourName": "Lime Green Clear", "swatch": "#A6DD2E", "model": "BDM-030",
            "delivery": "standard", "price": 30, "status": "pending", "source": "comet",
            "createdAt": ms(daysAgo: 0.02),
            "payment": ["method": "upfront", "paid": false] as JSON,
            "history": history([("pending", 0.02)], note: "Ordered over iMessage with Comet"),
        ])
        orders.append([
            "id": "s5", "business": "cs", "orderId": "CLEAR-012", "serial": "CS00000012",
            "customerName": "Noah Wright", "colourName": "Black", "swatch": "#1F1F23", "model": "BDM-040",
            "delivery": "express", "price": 37, "status": "shipped",
            "createdAt": ms(daysAgo: 41), "receivedAt": day(-38),
            "payment": ["method": "finance", "frequency": "monthly", "count": 3, "start": day(-40), "paid": [true, false, false]] as JSON,
            "history": history([("pending", 41), ("confirmed", 40), ("shipped", 35)]),
        ])
        orders.append([
            "id": "s6", "business": "cs", "orderId": "CLEAR-010", "serial": "CS00000010",
            "customerName": "Isla Morgan", "colourName": "Clear", "swatch": "#E4EBEF", "model": "BDM-020",
            "delivery": "standard", "price": 30, "status": "delivered",
            "createdAt": ms(daysAgo: Double(lastMonth)), "receivedAt": day(-lastMonth + 2),
            "payment": ["method": "upfront", "paid": true] as JSON,
            "history": history([("pending", Double(lastMonth)), ("shipped", Double(lastMonth - 12)), ("delivered", Double(lastMonth - 14))]),
        ])
        orders.append([
            "id": "s7", "business": "hack", "orderId": "HACK-005", "serial": "HC00000005",
            "customerName": "Ruby Shaw", "donor": "Casio fx-9750GIII", "price": 31, "status": "delivered",
            "createdAt": ms(daysAgo: 1), "receivedAt": day(-1),
            "payment": ["method": "upfront", "paid": true] as JSON,
            "history": history([("pending", 1), ("shipped", 0.5), ("delivered", 0.1)]),
        ])
        orders.append([
            "id": "s8", "business": "cs", "orderId": "CLEAR-013", "serial": "CS00000013",
            "customerName": "Ella Brooks", "colourName": "Emerald Clear", "swatch": "#3FBF8A", "model": "BDM-040",
            "delivery": "standard", "price": 30, "status": "confirmed",
            "createdAt": ms(daysAgo: 4),
            "payment": ["method": "upfront", "paid": false] as JSON,
            "history": history([("pending", 4), ("confirmed", 3)]),
        ])
        orders.append([
            "id": "s9", "business": "hack", "orderId": "HACK-007", "serial": "HC00000007",
            "customerName": "Finn Doyle", "donor": "TI-83 Premium CE", "price": 34, "status": "confirmed",
            "createdAt": ms(daysAgo: 2),
            "payment": ["method": "finance", "frequency": "weekly", "count": 4, "start": day(2), "paid": [Bool]()] as JSON,
            "history": history([("pending", 2), ("confirmed", 1)]),
        ])

        var colours: [JSON] = []
        colours.append([
            "id": "c1", "name": "Scarlet", "models": ["BDM-030", "BDM-040", "BDM-050"], "swatch": "#C8102E",
            "standard": ["available": false, "price": 30] as JSON,
            "express": ["available": true, "price": 37, "stock": 6, "lowAt": 2] as JSON,
        ])
        colours.append([
            "id": "c2", "name": "Dragon", "models": ["BDM-030", "BDM-040", "BDM-050"], "swatch": "#B8452A",
            "standard": ["available": false, "price": 30] as JSON,
            "express": ["available": true, "price": 44, "stock": 1, "lowAt": 2] as JSON,
        ])
        colours.append([
            "id": "c3", "name": "Lime Green Clear", "models": ["BDM-030", "BDM-040", "BDM-050"], "swatch": "#A6DD2E",
            "standard": ["available": true, "price": 30, "stock": 4] as JSON,
            "express": ["available": true, "price": 35] as JSON,
        ])

        return [
            "version": 1,
            "orders": orders,
            "outreach": [Any](),
            "security": NSNull(),
            "settings": [
                "businessNames": ["cs": "Chameleon", "hack": "Hackulator"],
                "cs": ["colours": colours, "models": ["BDM-010", "BDM-020", "BDM-030", "BDM-040", "BDM-050"]] as JSON,
                "turnaround": ["expressMin": 2, "expressMax": 5, "standardMin": 14, "standardMax": 35, "hackMax": 14, "dueSoonDays": 2],
                "parts": [Any](),
                "comet": ["enabled": true, "port": 8790] as JSON,
            ] as JSON,
        ]
    }
}
