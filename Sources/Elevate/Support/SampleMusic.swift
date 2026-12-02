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

    /// Made-up synced lyrics for the made-up sample song.
    static func lyrics() -> Lyrics {
        let lrc = """
        [00:00.00]
        [00:12.10]Streetlights blinking out across the bay
        [00:18.60]Radio whispering the words we never say
        [00:25.00]Hands on the wheel and nowhere else to be
        [00:31.50]Just the long road home and you right next to me
        [00:38.00]
        [00:44.20]Midnight drive, the city falling behind
        [00:50.70]Neon in the mirror and the stars in your eyes
        [00:57.10]Turn it up loud, let the bassline decide
        [01:03.60]Everything's alright on a midnight drive
        [01:12.40]Paper cup coffee going cold in my hand
        [01:19.00]Windows rolled down and the summer in our lungs
        [01:25.50]Singing every chorus like the night is always young
        [01:32.00]Counting all the exits till the morning comes
        [01:39.00]
        [01:46.20]Midnight drive, the city falling behind
        [01:52.70]Neon in the mirror and the stars in your eyes
        """
        return Lyrics(lines: LyricsData.parseLRC(lrc), instrumental: false)
    }

    static func artwork() -> NSImage {
        NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(colors: [.systemPink, .systemOrange, .systemYellow])?.draw(in: rect, angle: 35)
            return true
        }
    }
}
