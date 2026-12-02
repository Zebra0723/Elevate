import AppKit

/// A made-up song for snapshots and the Customise preview.
enum SampleMusic {
    static func track() -> NowPlayingTrack {
        NowPlayingTrack(
            title: "Midnight Drive",
            artist: "Neon Coast",
            album: "Elevate Sessions",
            bundleID: NowPlayingService.spotifyID,
            isPlaying: true,
            duration: 214,
            elapsed: 83,
            timestamp: Date(),
            playbackRate: 1
        )
    }

    static func artwork() -> NSImage {
        NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(colors: [.systemPink, .systemOrange, .systemYellow])?.draw(in: rect, angle: 35)
            return true
        }
    }
}
