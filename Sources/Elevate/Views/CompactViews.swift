import SwiftUI

/// Music live activity: album art left of the camera, bars on the right.
struct CompactMusicView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var nowPlaying: NowPlayingService

    var body: some View {
        CompactRow(gap: viewModel.notchSize.width) {
            ArtworkView(image: nowPlaying.artwork, size: max(16, viewModel.notchSize.height - 12), corner: 6)
        } trailing: {
            MusicBars(
                isPlaying: nowPlaying.track?.isPlaying ?? false,
                color: Color(nsColor: nowPlaying.artworkColor)
            )
            .frame(width: 20, height: 14)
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
        }
    }

    private var symbol: String {
        switch alert {
        case .pluggedIn: return "bolt.fill"
        case .unplugged: return "powerplug"
        case .fullyCharged: return "checkmark.circle.fill"
        case .lowBattery: return "exclamationmark.triangle.fill"
        }
    }

    private var percent: Int {
        switch alert {
        case .pluggedIn(let value), .unplugged(let value), .lowBattery(let value): return value
        case .fullyCharged: return 100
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
                        .fill(color)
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
