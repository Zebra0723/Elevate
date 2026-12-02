import AppKit

/// Made-up screenshots for snapshots and the Customise preview.
enum SampleShots {
    static func items(now: Date = Date()) -> [ScreenshotItem] {
        let looks: [(NSColor, NSColor, Double)] = [
            (.systemIndigo, .systemPink, 60),
            (.systemTeal, .systemBlue, 12 * 60),
            (.systemOrange, .systemRed, 70 * 60),
            (.systemGreen, .systemTeal, 26 * 3600),
        ]
        return looks.enumerated().map { index, look in
            ScreenshotItem(
                url: URL(fileURLWithPath: "/tmp/Elevate sample screenshot \(index + 1).png"),
                date: now.addingTimeInterval(-look.2),
                thumbnail: image(from: look.0, to: look.1, variant: index)
            )
        }
    }

    /// A window on a coloured background, like a screenshot of an app.
    static func image(from start: NSColor, to end: NSColor, variant: Int) -> NSImage {
        NSImage(size: NSSize(width: 480, height: 300), flipped: true) { rect in
            NSGradient(colors: [start, end])?.draw(in: rect, angle: 35)
            let window = rect.insetBy(dx: 46, dy: 34)
            NSColor(white: 0.12, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: window, xRadius: 14, yRadius: 14).fill()
            let dots: [NSColor] = [.systemRed, .systemYellow, .systemGreen]
            for (i, colour) in dots.enumerated() {
                colour.setFill()
                NSBezierPath(ovalIn: NSRect(x: window.minX + 16 + CGFloat(i) * 18, y: window.minY + 14, width: 11, height: 11)).fill()
            }
            NSColor(white: 1, alpha: 0.16).setFill()
            let widths: [CGFloat] = [0.7, 0.9, 0.55, 0.8, 0.4]
            for (i, fraction) in widths.enumerated() where i < 3 + variant % 3 {
                let line = NSRect(x: window.minX + 22, y: window.minY + 48 + CGFloat(i) * 30,
                                  width: (window.width - 44) * fraction, height: 14)
                NSBezierPath(roundedRect: line, xRadius: 7, yRadius: 7).fill()
            }
            return true
        }
    }
}
