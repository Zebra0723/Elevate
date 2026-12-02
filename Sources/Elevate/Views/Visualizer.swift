import SwiftUI

/// The music visualiser chosen in Customise: bars, a wave, or nothing.
struct Visualizer: View {
    let style: VisualizerStyle
    let isPlaying: Bool
    let color: Color

    var body: some View {
        switch style {
        case .bars:
            MusicBars(isPlaying: isPlaying, color: color)
        case .wave:
            MusicWave(isPlaying: isPlaying, color: color)
        case .off:
            Color.clear
        }
    }
}

/// A flowing line that calms to flat when paused.
struct MusicWave: View {
    let isPlaying: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { context in
            let time = CGFloat(context.date.timeIntervalSinceReferenceDate)
            Canvas { graphics, size in
                guard size.width > 1 else { return }
                let middle = size.height / 2
                let amplitude: CGFloat = isPlaying ? size.height * 0.4 * (0.65 + 0.35 * sin(time * 2.3)) : 0.5
                var path = Path()
                let steps = Int(size.width)
                for step in 0...steps {
                    let x = CGFloat(step)
                    let progress = x / size.width
                    let taper = sin(progress * .pi)
                    let y = middle + sin(progress * .pi * 3.2 + time * 7) * amplitude * taper
                    if step == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                graphics.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
