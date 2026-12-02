import SwiftUI

/// The open notch: a header row level with the camera, then a page: music
/// and clock (Home) or OrderTrack (Orders).
struct ExpandedView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var battery: BatteryService
    @ObservedObject var orders: OrderTrackService
    @ObservedObject var tennis: TennisBotService
    let namespace: Namespace.ID
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let tab = viewModel.activeTab

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    if viewModel.tabs.count > 1 {
                        NotchTabBar(viewModel: viewModel, nowPlaying: nowPlaying, orders: orders, tennis: tennis, namespace: namespace)
                        // The title only when it fits beside the tabs; the
                        // highlighted tab already says where you are.
                        ViewThatFits(in: .horizontal) {
                            Text(tabTitle(tab))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                            Color.clear.frame(width: 0, height: 0)
                        }
                        .id(tabTitle(tab))
                        .transition(.opacity)
                    } else if nowPlaying.isSpotifyRunning, let icon = nowPlaying.spotifyIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 16, height: 16)
                        Text(nowPlaying.track?.isPlaying == true ? "Now Playing" : "Spotify")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    } else if !settings.headerLabel.isEmpty {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                        Text(settings.headerLabel)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)

                Color.clear.frame(width: viewModel.notchSize.width)

                HStack(spacing: 10) {
                    if settings.showBatteryInHeader && battery.hasBattery {
                        HStack(spacing: 6) {
                            Text("\(battery.percent)%")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.75))
                            BatteryIcon(percent: battery.percent, charging: battery.isCharging || battery.isPluggedIn)
                        }
                    }
                    Button {
                        SettingsWindowController.shared.show()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .help("Customise Elevate")
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 18)
            .frame(height: viewModel.notchSize.height)

            ZStack {
                switch tab {
                case .home:
                    HStack(alignment: .center, spacing: 18) {
                        NowPlayingPanel(nowPlaying: nowPlaying, namespace: namespace)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if viewModel.showsLyricsColumn {
                            LyricsColumn(lyrics: viewModel.lyrics, tint: settings.accent(album: nowPlaying.artworkColor))
                                .frame(width: 212 * settings.size.factor)
                                .padding(.vertical, 2)
                                .transition(.opacity)
                        } else if settings.showClock {
                            ClockPanel(use24Hour: settings.use24HourClock)
                                .frame(width: 128 * settings.size.factor)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 16)
                    .transition(.tabPage(leading: true))
                case .orders:
                    OrdersPanel(viewModel: viewModel, orders: orders)
                        .transition(.tabPage(leading: viewModel.tab == .tennis || viewModel.tab == .screenshots))
                case .tennis:
                    TennisPanel(viewModel: viewModel, tennis: tennis)
                        .transition(.tabPage(leading: viewModel.tab == .screenshots))
                case .screenshots:
                    ScreenshotsPanel(viewModel: viewModel, shots: viewModel.screenshots)
                        .transition(.tabPage(leading: false))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(alignment: .bottomLeading) {
            // A soft glow in the album's colour behind the artwork.
            if tab == .home && nowPlaying.track != nil && settings.albumGlow {
                RadialGradient(
                    colors: [settings.accent(album: nowPlaying.artworkColor).opacity(0.3), Color.clear],
                    center: UnitPoint(x: 0.16, y: 0.62),
                    startRadius: 0,
                    endRadius: 260
                )
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: nowPlaying.artworkColor)
        .animation(.easeInOut(duration: 0.3), value: tab)
    }

    private func tabTitle(_ tab: NotchTab) -> String {
        switch tab {
        case .home:
            if nowPlaying.isSpotifyRunning {
                return nowPlaying.track?.isPlaying == true ? "Now Playing" : "Spotify"
            }
            return settings.headerLabel.isEmpty ? "Home" : settings.headerLabel
        case .orders:
            return "Orders"
        case .tennis:
            return "Tennis"
        case .screenshots:
            return "Screenshots"
        }
    }
}

extension AnyTransition {
    /// Pages slide a little towards their tab and fade, so switching feels sideways.
    static func tabPage(leading: Bool) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: leading ? -24 : 24)),
            removal: .opacity.combined(with: .offset(x: leading ? -24 : 24))
        )
    }
}

struct NowPlayingPanel: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let namespace: Namespace.ID
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let artSize = 100 * settings.size.factor
        if let track = nowPlaying.track {
            HStack(spacing: 14) {
                ArtworkView(image: nowPlaying.artwork, size: artSize, corner: 18)
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                    .shadow(color: settings.accent(album: nowPlaying.artworkColor).opacity(0.45), radius: 16, y: 6)
                    .onTapGesture { nowPlaying.openSpotify() }
                    .help("Open Spotify")

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text(track.artist.isEmpty ? track.album : track.artist)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .lineLimit(1)

                    ProgressScrubber(track: track, tint: settings.accent(album: nowPlaying.artworkColor)) { seconds in
                        nowPlaying.seek(to: seconds)
                    }
                    .padding(.top, 6)

                    HStack(spacing: 18) {
                        ControlButton("backward.fill", size: 15) { nowPlaying.send(.previous) }
                        ControlButton(track.isPlaying ? "pause.fill" : "play.fill", size: 21) { nowPlaying.send(.togglePlayPause) }
                        ControlButton("forward.fill", size: 15) { nowPlaying.send(.next) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            HStack(spacing: 14) {
                ArtworkView(image: nil, size: artSize, corner: 18)
                VStack(alignment: .leading, spacing: 4) {
                    Text(nowPlaying.isSpotifyRunning ? "Nothing playing" : "Spotify isn't open")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                    Text(emptyHint)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        nowPlaying.openSpotify()
                    } label: {
                        Text("Open Spotify")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color(red: 0.114, green: 0.725, blue: 0.329)))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 4)
                }
            }
        }
    }

    private var emptyHint: String {
        if case .unavailable(let reason) = nowPlaying.status {
            return "Now Playing isn't working: \(reason)."
        }
        return nowPlaying.isSpotifyRunning ? "Play something in Spotify." : "Open it and play something to see it here."
    }
}

struct ProgressScrubber: View {
    let track: NowPlayingTrack
    let tint: Color
    let onSeek: (Double) -> Void

    @State private var dragPosition: Double?

    init(track: NowPlayingTrack, tint: Color, onSeek: @escaping (Double) -> Void) {
        self.track = track
        self.tint = tint
        self.onSeek = onSeek
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = dragPosition ?? track.position(at: context.date)
            let fraction = track.duration > 0 ? min(max(position / track.duration, 0), 1) : 0

            VStack(spacing: 3) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(tint).frame(width: max(5, geometry.size.width * fraction))
                    }
                    .frame(height: dragPosition == nil ? 5 : 8)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard track.duration > 0, geometry.size.width > 0 else { return }
                                let x = min(max(value.location.x / geometry.size.width, 0), 1)
                                dragPosition = x * track.duration
                            }
                            .onEnded { _ in
                                if let target = dragPosition { onSeek(target) }
                                dragPosition = nil
                            }
                    )
                }
                .frame(height: 12)
                .animation(.easeOut(duration: 0.15), value: dragPosition == nil)

                HStack {
                    Text(Self.format(position))
                    Spacer()
                    Text(track.duration > 0 ? "-" + Self.format(max(track.duration - position, 0)) : "Live")
                }
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.45))
            }
        }
    }

    static func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct ControlButton: View {
    let symbol: String
    let size: CGFloat
    let action: () -> Void

    @State private var hovering = false

    init(_ symbol: String, size: CGFloat = 16, action: @escaping () -> Void) {
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: size + 20, height: size + 14)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.14 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct ClockPanel: View {
    var use24Hour = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .trailing, spacing: 1) {
                Text(timeText(context.date))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .monospacedDigit()
                Text(context.date, format: .dateTime.weekday(.wide))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
                Text(context.date, format: .dateTime.day().month(.wide))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func timeText(_ date: Date) -> String {
        if use24Hour {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        }
        return date.formatted(.dateTime.hour().minute())
    }
}
