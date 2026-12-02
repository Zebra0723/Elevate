import SwiftUI

/// The line being sung, just under the closed notch. Each new line rises in
/// from a blur as the old one floats away.
struct LyricStrip: View {
    @ObservedObject var lyrics: LyricsService
    let tint: Color

    var body: some View {
        let line = lyrics.currentLine
        let isGap = line?.isEmpty ?? true

        ZStack {
            Group {
                if isGap {
                    Image(systemName: "music.note")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(tint.opacity(0.9))
                        .symbolEffect(.pulse)
                } else {
                    Text(line ?? "")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .id(lyrics.index ?? -1)
            .transition(.lyricLine)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: lyrics.index)
    }
}

/// Scrolling lyrics in the open notch: the line before, the line being sung
/// (bright and full size) and the next ones.
struct LyricsColumn: View {
    @ObservedObject var lyrics: LyricsService
    let tint: Color

    var body: some View {
        let lines = lyrics.lyrics?.lines ?? []
        let current = lyrics.index ?? -1
        let first = max(current - 1, 0)
        let last = min(max(current, 0) + 3, lines.count)

        // The lines sit in an overlay so long, wrapped lines can never make
        // the open notch taller; they spill under the fade instead.
        Color.clear
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: 7) {
                    if first < last {
                        ForEach(first..<last, id: \.self) { index in
                            LyricRow(text: lines[index].text, isCurrent: index == current, isPast: index < current, tint: tint)
                                .transition(.lyricLine)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.12),
                        .init(color: .black, location: 0.82),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .animation(.spring(response: 0.5, dampingFraction: 0.86), value: current)
            .help("Lyrics from LRCLIB")
    }
}

struct LyricRow: View {
    let text: String
    let isCurrent: Bool
    let isPast: Bool
    let tint: Color

    var body: some View {
        Group {
            if text.isEmpty {
                Image(systemName: "music.note")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isCurrent ? tint : Color.white.opacity(0.35))
            } else {
                Text(text)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(isCurrent ? 1 : (isPast ? 0.28 : 0.42)))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .scaleEffect(isCurrent ? 1 : 0.86, anchor: .leading)
        .blur(radius: isCurrent ? 0 : 0.4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LyricBlur: ViewModifier {
    let offset: CGFloat
    let active: Bool

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? 6 : 0)
            .opacity(active ? 0 : 1)
            .offset(y: active ? offset : 0)
    }
}

extension AnyTransition {
    /// New lines rise in from below; old ones float up and away.
    static var lyricLine: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: LyricBlur(offset: 12, active: true), identity: LyricBlur(offset: 12, active: false)),
            removal: .modifier(active: LyricBlur(offset: -12, active: true), identity: LyricBlur(offset: -12, active: false))
        )
    }
}
