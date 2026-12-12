import SwiftUI

/// Music live activity: album art left of the camera, bars on the right.
struct CompactMusicView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    let namespace: Namespace.ID
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        if viewModel.showsLyricStrip {
            VStack(spacing: 0) {
                row
                    .frame(height: viewModel.notchSize.height)
                LyricStrip(lyrics: viewModel.lyrics, tint: settings.accent(album: nowPlaying.artworkColor))
                    .frame(maxHeight: .infinity)
                    .padding(.bottom, 2)
                    .transition(.opacity)
            }
        } else {
            row
        }
    }

    private var row: some View {
        CompactRow(gap: viewModel.notchSize.width) {
            ArtworkView(image: nowPlaying.artwork, size: max(16, viewModel.notchSize.height - 12), corner: 6)
                .matchedGeometryEffect(id: "artwork", in: namespace)
        } trailing: {
            Visualizer(
                style: settings.visualizer,
                isPlaying: nowPlaying.track?.isPlaying ?? false,
                color: settings.accent(album: nowPlaying.artworkColor)
            )
            .frame(width: settings.visualizer == .wave ? 26 : 20, height: 14)
        }
    }
}

/// A new song: bigger art on the left, title and artist under the camera.
struct TrackPopView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService
    let title: String
    let artist: String
    let namespace: Namespace.ID
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let artSize = max(30, viewModel.bodySize.height - 22)
        let side: CGFloat = 14 + artSize + 12

        ZStack(alignment: .top) {
            HStack(alignment: .center, spacing: 0) {
                ArtworkView(image: nowPlaying.artwork, size: artSize, corner: 12)
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                    .shadow(color: settings.accent(album: nowPlaying.artworkColor).opacity(0.4), radius: 8, y: 2)
                Spacer(minLength: 0)
                Visualizer(
                    style: settings.visualizer,
                    isPlaying: nowPlaying.track?.isPlaying ?? false,
                    color: settings.accent(album: nowPlaying.artworkColor)
                )
                .frame(width: settings.visualizer == .wave ? 26 : 20, height: 14)
            }
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)

            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                if !artist.isEmpty {
                    Text(artist)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
            .lineLimit(1)
            .padding(.horizontal, side)
            .frame(maxWidth: .infinity)
            .frame(height: viewModel.bodySize.height - viewModel.notchSize.height)
            .padding(.top, viewModel.notchSize.height - 2)
        }
    }
}

/// Short pop-ups such as "Charging 82%".
struct AlertView: View {
    let alert: NotchAlert
    let gap: CGFloat

    var body: some View {
        CompactRow(gap: gap) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white)
        } trailing: {
            HStack(spacing: 6) {
                Text("\(percent)%")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint)
                BatteryIcon(percent: percent, charging: charging)
            }
        }
    }

    private var title: String {
        switch alert {
        case .pluggedIn: return "Charging"
        case .unplugged: return "On Battery"
        case .fullyCharged: return "Charged"
        case .lowBattery: return "Low Battery"
        case .nowPlaying(let title, _): return title
        case .newOrder(let order, _): return order.orderID
        case .orderReminder(let item, _): return item.title
        case .tennisPicks(let picks): return picks.competition
        case .tennisFailure(let run): return run.name
        case .screenshot: return "Screenshot"
        case .todo(let todo): return todo.title
        case .headphones(let info): return info.name
        }
    }

    private var symbol: String {
        switch alert {
        case .pluggedIn: return "bolt.fill"
        case .unplugged: return "powerplug"
        case .fullyCharged: return "checkmark.circle.fill"
        case .lowBattery: return "exclamationmark.triangle.fill"
        case .nowPlaying: return "music.note"
        case .newOrder, .orderReminder: return "shippingbox.fill"
        case .tennisPicks, .tennisFailure: return "tennisball.fill"
        case .screenshot: return "camera.viewfinder"
        case .todo: return "checklist"
        case .headphones: return "headphones"
        }
    }

    private var percent: Int {
        switch alert {
        case .pluggedIn(let value), .unplugged(let value), .lowBattery(let value): return value
        case .headphones(let info): return info.battery ?? 100
        case .fullyCharged, .nowPlaying, .newOrder, .orderReminder, .tennisPicks, .tennisFailure, .screenshot, .todo: return 100
        }
    }

    private var charging: Bool {
        switch alert {
        case .pluggedIn, .fullyCharged: return true
        default: return false
        }
    }

    private var tint: Color {
        switch alert {
        case .pluggedIn, .fullyCharged: return .green
        case .unplugged: return .white
        case .lowBattery: return .red
        case .nowPlaying, .newOrder, .orderReminder, .tennisPicks, .tennisFailure, .screenshot, .todo, .headphones: return .white
        }
    }
}

/// Bouncing bars, tinted with the album colour. They settle when paused.
struct MusicBars: View {
    let isPlaying: Bool
    let color: Color
    var barCount = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let i = Double(index)
                    let wave = abs(sin(t * (2.7 + i * 1.3) + i * 1.9)) * 0.65 + abs(sin(t * (1.1 + i * 0.7))) * 0.35
                    let level = isPlaying ? 0.25 + 0.75 * wave : 0.2
                    Capsule()
                        .fill(LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 3, height: max(3, 14 * level))
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct BatteryIcon: View {
    let percent: Int
    let charging: Bool

    private var fill: Color {
        if charging { return .green }
        return percent <= 20 ? .red : .white
    }

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(fill)
                    .frame(width: max(2, 21 * CGFloat(min(max(percent, 0), 100)) / 100))
                    .padding(1.5)
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .heavy))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: 24, height: 12)
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.white.opacity(0.45))
                .frame(width: 1.5, height: 4)
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(
                    colors: [Color(white: 0.28), Color(white: 0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
