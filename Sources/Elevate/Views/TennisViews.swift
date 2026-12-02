import AppKit
import SwiftUI

enum TennisPalette {
    /// Tennis ball yellow-green.
    static let ball = Color(red: 0.84, green: 0.93, blue: 0.25)

    static func state(_ state: TennisRunState) -> Color {
        switch state {
        case .success: return OrdersPalette.good
        case .failure: return OrdersPalette.bad
        case .running: return OrdersPalette.warn
        case .queued: return OrdersPalette.info
        case .cancelled, .skipped: return Color.white.opacity(0.35)
        }
    }

    static func confidence(_ value: Int) -> Color {
        if value >= 70 { return OrdersPalette.good }
        if value >= 55 { return ball }
        return OrdersPalette.warn
    }
}

/// The Tennis page: the bots on the left, the latest picks on the right.
struct TennisPanel: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var tennis: TennisBotService

    var body: some View {
        Group {
            if let summary = tennis.summary, tennis.status == .ready {
                HStack(alignment: .top, spacing: 14) {
                    BotList(runs: summary.runs, open: open)
                        .frame(width: 196)
                    PicksCard(summary: summary, tennis: tennis, open: open)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            } else {
                setUpState
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
    }

    private var setUpState: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(
                        colors: [TennisPalette.ball, Color(red: 0.2, green: 0.62, blue: 0.36)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Image(systemName: "tennisball.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.2), radius: 3, y: 1)
            }
            .frame(width: 96, height: 96)
            .opacity(tennis.status == .loading ? 0.5 : 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                if tennis.status != .loading {
                    Button {
                        viewModel.close()
                        SettingsWindowController.shared.show()
                    } label: {
                        Text(tennis.status == .notConnected ? "Connect" : "Open Customise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(TennisPalette.ball))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
    }

    private var title: String {
        switch tennis.status {
        case .loading: return "Checking on the tennis bot…"
        case .notConnected: return "Connect TennisTVBot"
        case .tokenRejected: return "GitHub didn't accept the token"
        case .noAccess: return "The token can't see TennisTVBot"
        case .failed: return "Couldn't reach GitHub"
        case .ready: return "No bot runs yet"
        }
    }

    private var hint: String {
        switch tennis.status {
        case .notConnected:
            return "It's private on GitHub, so Elevate needs a token to read it. Add one in Customise (or sign in to the GitHub CLI)."
        case .tokenRejected:
            return "It may have expired. Make a new one and paste it in Customise."
        case .noAccess:
            return "Give the token access to TennisTVBot, with Contents and Actions permissions."
        case .failed(let reason):
            return "\(reason). Elevate tries again every 5 minutes."
        default:
            return "Bot runs, picks and the free-game scout show up here."
        }
    }

    private func open(_ url: URL?) {
        NSWorkspace.shared.open(url ?? TennisBotData.actionsURL)
        viewModel.close()
    }
}

/// Each bot's latest run: a coloured dot, its name and when.
struct BotList: View {
    let runs: [TennisBotRun]
    let open: (URL?) -> Void

    init(runs: [TennisBotRun], open: @escaping (URL?) -> Void) {
        self.runs = runs
        self.open = open
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Bots")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.5))
                .padding(.leading, 6)
            if runs.isEmpty {
                Text("No runs yet")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .padding(.leading, 6)
            }
            ForEach(runs.prefix(5)) { run in
                BotRow(run: run) { open(run.url) }
            }
        }
    }
}

struct BotRow: View {
    let run: TennisBotRun
    let action: () -> Void

    @State private var hovering = false

    init(run: TennisBotRun, action: @escaping () -> Void) {
        self.run = run
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(TennisPalette.state(run.state))
                    .symbolEffect(.pulse, isActive: run.state == .running || run.state == .queued)
                Text(run.name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                Spacer(minLength: 4)
                Text(detail)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(run.state == .failure ? OrdersPalette.bad : Color.white.opacity(0.45))
            }
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: 21)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.1 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help("\(run.workflow): open this run on GitHub")
    }

    private var detail: String {
        switch run.state {
        case .running: return "running"
        case .queued: return "queued"
        case .failure: return "failed \(TennisBotData.ago(run.at))"
        case .cancelled: return "cancelled"
        case .success, .skipped: return TennisBotData.ago(run.at)
        }
    }
}

/// The newest picks, the Run button, accuracy and the scout.
struct PicksCard: View {
    let summary: TennisBotSummary
    @ObservedObject var tennis: TennisBotService
    let open: (URL?) -> Void

    init(summary: TennisBotSummary, tennis: TennisBotService, open: @escaping (URL?) -> Void) {
        self.summary = summary
        self.tennis = tennis
        self.open = open
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "tennisball.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(TennisPalette.ball)
                Text(summary.picks?.competition ?? "No picks yet")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if let date = summary.picks?.submittedAt {
                    Text(date, format: .dateTime.day().month(.abbreviated))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .fixedSize()
                }
                Spacer(minLength: 4)
                RunButton(tennis: tennis)
            }

            if let picks = summary.picks, !picks.picks.isEmpty {
                VStack(spacing: 2) {
                    ForEach(picks.picks.prefix(3)) { pick in
                        PickRow(pick: pick) { open(picks.url) }
                    }
                }
            } else {
                Text("Picks show up here once the bot submits them for a tournament.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                if let picks = summary.picks, picks.picks.count > 3 {
                    chip("+\(picks.picks.count - 3) more", symbol: "list.bullet",
                         help: "See all \(picks.picks.count) picks on GitHub") { open(picks.url) }
                }
                if let accuracy = summary.accuracy {
                    let percent = Int(accuracy.percent.rounded())
                    chip("\(percent)% right", symbol: "target",
                         help: "Right on \(percent)% of \(accuracy.predicted) graded picks") {
                        open(TennisBotData.repoURL.appendingPathComponent("tree/\(TennisBotData.branch)/reports"))
                    }
                }
                if let scout = summary.scout {
                    chip("\(scout.open) free games", symbol: "binoculars.fill",
                         help: "Free games the scout found open") { open(TennisBotData.scoutURL) }
                }
            }
        }
    }

    private func chip(_ text: String, symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 8.5, weight: .bold))
                Text(text)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.white.opacity(0.7))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(PressableStyle())
        .help(help)
    }
}

struct PickRow: View {
    let pick: TennisPick
    let action: () -> Void

    @State private var hovering = false

    init(pick: TennisPick, action: @escaping () -> Void) {
        self.pick = pick
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(pick.winner)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .layoutPriority(1)
                if !pick.loser.isEmpty {
                    Text("beats \(TennisBotData.surname(pick.loser))")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
                Spacer(minLength: 4)
                Text("\(pick.confidence)%")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(TennisPalette.confidence(pick.confidence))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(TennisPalette.confidence(pick.confidence).opacity(0.16)))
            }
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.1 : 0.05))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help("Open these picks on GitHub")
    }
}

/// Starts the Tennis TV bot now, and says how that went.
struct RunButton: View {
    @ObservedObject var tennis: TennisBotService

    var body: some View {
        Button {
            tennis.runNow()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 8.5, weight: .bold))
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(background))
        }
        .buttonStyle(PressableStyle())
        .disabled(tennis.runRequest == .sending)
        .help(help)
        .animation(.easeOut(duration: 0.2), value: tennis.runRequest)
    }

    private var symbol: String {
        switch tennis.runRequest {
        case .sending: return "ellipsis"
        case .started: return "checkmark"
        case .failed: return "exclamationmark.triangle.fill"
        case nil: return "play.fill"
        }
    }

    private var label: String {
        switch tennis.runRequest {
        case .sending: return "Starting"
        case .started: return "Started"
        case .failed: return "Couldn't start"
        case nil: return "Run now"
        }
    }

    private var help: String {
        if case .failed(let reason) = tennis.runRequest { return reason }
        return "Run the Tennis TV bot on GitHub now"
    }

    private var foreground: Color {
        switch tennis.runRequest {
        case .failed: return OrdersPalette.bad
        case .started: return OrdersPalette.good
        default: return Color.black
        }
    }

    private var background: Color {
        switch tennis.runRequest {
        case .failed: return OrdersPalette.bad.opacity(0.18)
        case .started: return OrdersPalette.good.opacity(0.18)
        default: return TennisPalette.ball
        }
    }
}
