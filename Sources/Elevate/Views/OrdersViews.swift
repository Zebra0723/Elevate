import SwiftUI

/// OrderTrack's colours, so the notch matches the app.
enum OrdersPalette {
    static let chameleon = Color(red: 1.0, green: 0.42, blue: 0.353)   // #FF6B5A
    static let hackulator = Color(red: 0.961, green: 0.647, blue: 0.141) // #F5A524
    static let bad = Color(red: 1.0, green: 0.37, blue: 0.34)
    static let warn = Color(red: 1.0, green: 0.74, blue: 0.28)
    static let info = Color(red: 0.48, green: 0.64, blue: 1.0)
    static let good = Color(red: 0.33, green: 0.85, blue: 0.5)

    static func tone(_ tone: OrderAttention.Tone) -> Color {
        switch tone {
        case .bad: return bad
        case .warn: return warn
        case .info: return info
        }
    }

    static func business(_ business: OrderBusiness) -> Color {
        business == .cs ? chameleon : hackulator
    }

    /// The shell colour of a Chameleon order, if it has one.
    static func swatch(_ hex: String?) -> Color? {
        guard let hex else { return nil }
        return AppSettings.color(fromHex: hex.replacingOccurrences(of: "#", with: "").uppercased())
    }

    static func symbol(_ kind: OrderAttention.Kind) -> String {
        switch kind {
        case .overdue: return "exclamationmark.triangle.fill"
        case .dueSoon: return "clock.fill"
        case .payment: return "sterlingsign"
        case .stock: return "shippingbox.fill"
        case .toConfirm: return "checkmark"
        case .appClosed: return "bubble.left.and.exclamationmark.bubble.right.fill"
        }
    }

    static func symbol(_ business: OrderBusiness) -> String {
        business == .cs ? "gamecontroller.fill" : "plus.forwardslash.minus"
    }
}

// MARK: - Tabs

/// The two pages of the open notch, as a little switch in the header.
struct NotchTabBar: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var orders: OrderTrackService
    @ObservedObject var tennis: TennisBotService
    let namespace: Namespace.ID

    var body: some View {
        HStack(spacing: 2) {
            button(.home, help: "Music and clock") {
                if nowPlaying.isSpotifyRunning, let icon = nowPlaying.spotifyIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: "music.note")
                }
            }
            if viewModel.isTabEnabled(.orders) {
                button(.orders, help: "Orders") {
                    Image(systemName: "shippingbox.fill")
                        .overlay(alignment: .topTrailing) { dot(orders.hasUrgent) }
                }
            }
            if viewModel.isTabEnabled(.tennis) {
                button(.tennis, help: "Tennis bot") {
                    Image(systemName: "tennisball.fill")
                        .overlay(alignment: .topTrailing) { dot(tennis.hasProblem) }
                }
            }
            if viewModel.isTabEnabled(.screenshots) {
                button(.screenshots, help: "Screenshots") {
                    Image(systemName: "camera.viewfinder")
                }
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    @ViewBuilder
    private func dot(_ show: Bool) -> some View {
        if show {
            Circle()
                .fill(OrdersPalette.bad)
                .frame(width: 6, height: 6)
                .offset(x: 4, y: -3)
        }
    }

    private func button<Icon: View>(_ tab: NotchTab, help: String, @ViewBuilder icon: () -> Icon) -> some View {
        let selected = viewModel.activeTab == tab
        return Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                viewModel.tab = tab
            }
            if tab == .tennis { tennis.refreshIfStale() }
        } label: {
            icon()
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(selected ? 1 : 0.5))
                .frame(width: viewModel.tabs.count > 3 ? 24 : (viewModel.tabs.count > 2 ? 26 : 30), height: 20)
                .background {
                    if selected {
                        Capsule()
                            .fill(Color.white.opacity(0.17))
                            .matchedGeometryEffect(id: "tab-highlight", in: namespace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .help(help)
    }
}

// MARK: - Orders page

/// The Orders page: four numbers on the left, the week and what needs you on the right.
struct OrdersPanel: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var orders: OrderTrackService
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        Group {
            if let summary = orders.summary, summary.total > 0 {
                HStack(alignment: .center, spacing: 14) {
                    tiles(summary)
                        .frame(width: 228)
                    VStack(alignment: .leading, spacing: 8) {
                        WeekStrip(days: summary.week)
                        AttentionList(items: orders.attention, hideMoney: settings.hideMoney) {
                            openOrderTrack()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            } else {
                emptyState
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
    }

    private func tiles(_ summary: OrdersSummary) -> some View {
        let month = monthChange(summary)
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                StatTile(
                    symbol: "shippingbox.fill",
                    label: "Open",
                    value: "\(summary.open)",
                    detail: summary.inProgress > 0 ? "\(summary.inProgress) in progress" : "\(summary.waitingToArrive) waiting",
                    detailColor: Color.white.opacity(0.45),
                    action: openOrderTrack
                )
                StatTile(
                    symbol: "clock.fill",
                    label: "Due this week",
                    value: "\(summary.dueThisWeek)",
                    detail: summary.overdue > 0 ? "\(summary.overdue) overdue" : "None overdue",
                    detailColor: summary.overdue > 0 ? OrdersPalette.bad : Color.white.opacity(0.45),
                    action: openOrderTrack
                )
            }
            HStack(spacing: 6) {
                StatTile(
                    symbol: "sterlingsign.circle.fill",
                    label: "To collect",
                    value: settings.money(summary.toCollect, short: true),
                    detail: summary.overduePayments > 0
                        ? "\(summary.overduePayments) payment\(summary.overduePayments == 1 ? "" : "s") late"
                        : "Nothing late",
                    detailColor: summary.overduePayments > 0 ? OrdersPalette.bad : Color.white.opacity(0.45),
                    action: openOrderTrack
                )
                StatTile(
                    symbol: "chart.line.uptrend.xyaxis",
                    label: "This month",
                    value: settings.money(summary.revenueThisMonth, short: true),
                    detail: month.text,
                    detailColor: month.color,
                    action: openOrderTrack
                )
            }
        }
    }

    private func monthChange(_ summary: OrdersSummary) -> (text: String, color: Color) {
        let previous = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
        let month = previous.formatted(.dateTime.month(.abbreviated))
        guard summary.revenueLastMonth > 0 else {
            return ("No sales in \(month)", Color.white.opacity(0.45))
        }
        let change = Int(((summary.revenueThisMonth - summary.revenueLastMonth) / summary.revenueLastMonth * 100).rounded())
        return (
            "\(change >= 0 ? "+" : "")\(change)% vs \(month)",
            change >= 0 ? OrdersPalette.good : OrdersPalette.bad
        )
    }

    @ViewBuilder
    private var emptyState: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(
                        colors: [OrdersPalette.chameleon, OrdersPalette.hackulator],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 96, height: 96)
            .opacity(orders.status == .loading ? 0.5 : 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(emptyTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(emptyHint)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                if orders.isAppInstalled {
                    Button(action: openOrderTrack) {
                        Text("Open OrderTrack")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(OrdersPalette.chameleon))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
    }

    private var emptyTitle: String {
        switch orders.status {
        case .loading: return "Loading orders…"
        case .notFound: return orders.isAppInstalled ? "No orders yet" : "OrderTrack isn't on this Mac"
        case .unreadable: return "Couldn't read your orders"
        case .ready: return "No orders yet"
        }
    }

    private var emptyHint: String {
        switch orders.status {
        case .unreadable(let reason):
            return reason
        case .notFound where !orders.isAppInstalled:
            return "Install OrderTrack and your orders, deadlines and payments show up here."
        default:
            return "New orders show up here the moment OrderTrack saves them, Comet ones included."
        }
    }

    private func openOrderTrack() {
        OrderTrackService.openApp()
        viewModel.close()
    }
}

struct StatTile: View {
    let symbol: String
    let label: String
    let value: String
    let detail: String
    let detailColor: Color
    let action: () -> Void

    @State private var hovering = false

    init(symbol: String, label: String, value: String, detail: String, detailColor: Color, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.value = value
        self.detail = detail
        self.detailColor = detailColor
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .bold))
                    Text(label)
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(Color.white.opacity(0.5))
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white)
                    .minimumScaleFactor(0.6)
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(detailColor)
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.11 : 0.065))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help("Open OrderTrack")
    }
}

/// The next 7 days: a red dot for ship-by dates, a blue one for payments due.
struct WeekStrip: View {
    let days: [OrderDay]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                VStack(spacing: 1) {
                    Text(day.date, format: .dateTime.weekday(.abbreviated))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.white.opacity(index == 0 ? 0.8 : 0.45))
                    Text(day.date, format: .dateTime.day())
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white)
                    HStack(spacing: 2) {
                        if day.ships > 0 {
                            Circle().fill(OrdersPalette.chameleon).frame(width: 4, height: 4)
                        }
                        if day.payments > 0 {
                            Circle().fill(OrdersPalette.info).frame(width: 4, height: 4)
                        }
                    }
                    .frame(height: 4)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(index == 0 ? 0.14 : 0.05))
                )
                .help(tooltip(for: day))
            }
        }
    }

    private func tooltip(for day: OrderDay) -> String {
        var parts: [String] = []
        if day.ships > 0 { parts.append("\(day.ships) to ship") }
        if day.payments > 0 { parts.append("\(day.payments) payment\(day.payments == 1 ? "" : "s") due") }
        return parts.isEmpty ? "Nothing due" : parts.joined(separator: ", ")
    }
}

/// The first two things that need you, or "All caught up".
struct AttentionList: View {
    let items: [OrderAttention]
    let hideMoney: Bool
    let onTap: () -> Void

    init(items: [OrderAttention], hideMoney: Bool, onTap: @escaping () -> Void) {
        self.items = items
        self.hideMoney = hideMoney
        self.onTap = onTap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(items.isEmpty ? "All caught up" : "Needs attention")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.5))
                Spacer()
                if items.count > 2 {
                    Text("+\(items.count - 2) more")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.4))
                }
            }
            if items.isEmpty {
                AttentionRow(
                    symbol: "checkmark",
                    color: OrdersPalette.good,
                    title: "Nothing needs you",
                    subtitle: "Every order and payment is on time",
                    action: onTap
                )
            } else {
                ForEach(items.prefix(2)) { item in
                    AttentionRow(
                        symbol: OrdersPalette.symbol(item.kind),
                        color: OrdersPalette.tone(item.tone),
                        title: item.title,
                        subtitle: hideMoney ? item.privateSubtitle : item.subtitle,
                        action: onTap
                    )
                }
            }
        }
    }
}

struct AttentionRow: View {
    let symbol: String
    let color: Color
    let title: String
    let subtitle: String
    let action: () -> Void

    @State private var hovering = false

    init(symbol: String, color: Color, title: String, subtitle: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.color = color
        self.title = title
        self.subtitle = subtitle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(color.opacity(0.18)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.1 : 0.05))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help("Open OrderTrack")
    }
}

// MARK: - Pop-ups

/// A card dropping just below the camera: "New Chameleon order", an order
/// reminder, new tennis picks or a failed bot.
struct CardPopView: View {
    @ObservedObject var viewModel: NotchViewModel
    let alert: NotchAlert
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let iconSize = max(30, viewModel.bodySize.height - 22)
        let iconWidth = alert.isScreenshot ? iconSize * 1.5 : iconSize
        let side: CGFloat = 14 + iconWidth + 12

        ZStack(alignment: .top) {
            HStack(alignment: .center, spacing: 0) {
                icon(size: iconSize)
                Spacer(minLength: 0)
                trailing
                    .frame(width: side - 14, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)

            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            .lineLimit(1)
            .padding(.horizontal, side)
            .frame(maxWidth: .infinity)
            .frame(height: viewModel.bodySize.height - viewModel.notchSize.height)
            .padding(.top, viewModel.notchSize.height - 2)
        }
    }

    @ViewBuilder
    private func icon(size: CGFloat) -> some View {
        if case .screenshot(let item) = alert {
            ScreenshotThumb(item: item, shots: viewModel.screenshots, width: size * 1.5, height: size, corner: 12)
        } else {
            symbolIcon(size: size)
        }
    }

    private func symbolIcon(size: CGFloat) -> some View {
        let (symbol, color) = iconStyle
        return ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [color, color.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.25), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.4), radius: 8, y: 2)
    }

    private var iconStyle: (String, Color) {
        switch alert {
        case .newOrder(let order, _):
            let color = OrdersPalette.swatch(order.swatch) ?? OrdersPalette.business(order.business)
            return (OrdersPalette.symbol(order.business), color)
        case .orderReminder(let item, _):
            return (OrdersPalette.symbol(item.kind), OrdersPalette.tone(item.tone))
        case .tennisPicks:
            return ("tennisball.fill", TennisPalette.ball)
        case .tennisFailure:
            return ("exclamationmark.triangle.fill", OrdersPalette.bad)
        case .todo(let todo):
            return (todo.symbol, todo.colour)
        default:
            return ("shippingbox.fill", OrdersPalette.chameleon)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch alert {
        case .newOrder(let order, let count):
            VStack(alignment: .trailing, spacing: 2) {
                if !settings.hideMoney && count == 1 {
                    Text(settings.money(order.price))
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(OrdersPalette.good)
                }
                if order.fromComet {
                    HStack(spacing: 3) {
                        Image(systemName: "message.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("Comet")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.white.opacity(0.6))
                }
            }
            .lineLimit(1)
        case .tennisPicks(let picks):
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(picks.picks.count)")
                    .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(TennisPalette.ball)
                Text(picks.picks.count == 1 ? "pick" : "picks")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
        case .orderReminder(_, let more) where more > 0:
            Text("+\(more)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.14)))
        case .todo(let todo) where todo.more > 0:
            Text("+\(todo.more)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.14)))
        default:
            EmptyView()
        }
    }

    private var title: String {
        switch alert {
        case .newOrder(let order, let count):
            return count == 1 ? "New \(order.businessName) order" : "\(count) new orders"
        case .orderReminder(let item, _):
            return item.title
        case .tennisPicks(let picks):
            return "Picks in for \(picks.competition)"
        case .tennisFailure(let run):
            return "\(run.name) bot failed"
        case .screenshot:
            return "Screenshot saved"
        case .todo(let todo):
            return todo.title
        default:
            return ""
        }
    }

    private var subtitle: String {
        switch alert {
        case .newOrder(let order, let count):
            if count > 1 { return "Latest: \(order.orderID) from \(order.customer)" }
            return [order.orderID, order.customer, order.item].filter { !$0.isEmpty }.joined(separator: " · ")
        case .orderReminder(let item, _):
            return settings.hideMoney ? item.privateSubtitle : item.subtitle
        case .tennisPicks(let picks):
            guard let top = picks.picks.max(by: { $0.confidence < $1.confidence }) else { return "Submitted" }
            return "\(top.winner) to beat \(TennisBotData.surname(top.loser)), \(top.confidence)% sure"
        case .tennisFailure(let run):
            return "Failed \(TennisBotData.ago(run.at)). Click to see the bots."
        case .screenshot:
            return "Drag it anywhere · click to copy"
        case .todo(let todo):
            return todo.subtitle
        default:
            return ""
        }
    }
}
