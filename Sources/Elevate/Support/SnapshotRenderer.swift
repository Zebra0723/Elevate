import AppKit
import SwiftUI

/// Renders each notch state to a PNG over a fake wallpaper and menu bar.
/// Run with `Elevate --snapshot <dir>`; CI uploads the results.
@MainActor
enum SnapshotRenderer {
    static func renderAll(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let artwork = SampleMusic.artwork()
        let track = SampleMusic.track()

        let nowPlaying = NowPlayingService()
        let battery = BatteryService()
        battery.setPreview(percent: 82, charging: true)
        let viewModel = NotchViewModel(nowPlaying: nowPlaying, battery: battery)
        viewModel.notchSize = CGSize(width: 185, height: 32)

        let states: [(String, () -> Void)] = [
            ("1-idle", {
                nowPlaying.setPreview(track: nil, artwork: nil)
                viewModel.applyPreview()
            }),
            ("2-peek", {
                viewModel.applyPreview(hovering: true)
            }),
            ("3-compact-music", {
                nowPlaying.setPreview(track: track, artwork: artwork)
                viewModel.applyPreview(music: true)
            }),
            ("3b-song-change", {
                nowPlaying.setPreview(track: track, artwork: artwork)
                viewModel.applyPreview(alert: .nowPlaying(title: track.title, artist: track.artist), music: true)
            }),
            ("4-alert-charging", {
                viewModel.applyPreview(alert: .pluggedIn(percent: 82))
            }),
            ("5-alert-low", {
                viewModel.applyPreview(alert: .lowBattery(percent: 10))
            }),
            ("6-expanded-music", {
                nowPlaying.setPreview(track: track, artwork: artwork)
                viewModel.applyPreview(hovering: true, expanded: true, music: true)
            }),
            ("7-expanded-empty", {
                nowPlaying.setPreview(track: nil, artwork: nil)
                viewModel.applyPreview(hovering: true, expanded: true)
            }),
        ]

        for (name, setUp) in states {
            setUp()
            let renderer = ImageRenderer(content: SnapshotScene(viewModel: viewModel))
            renderer.scale = 2
            guard let image = renderer.nsImage,
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else {
                print("snapshot \(name): failed to render")
                continue
            }
            write(png, named: name, in: directory)
        }

        renderSettingsWindow(to: directory)
    }

    private static func write(_ png: Data, named name: String, in directory: URL) {
        let url = directory.appendingPathComponent("\(name).png")
        do {
            try png.write(to: url)
            print("snapshot \(name): \(url.path)")
        } catch {
            print("snapshot \(name): \(error.localizedDescription)")
        }
    }

    /// The Customise window, drawn through AppKit so its controls render.
    private static func renderSettingsWindow(to directory: URL) {
        let size = NSSize(width: 540, height: 1500)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: SettingsView().frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            print("snapshot 9-settings: failed to render")
            return
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            write(png, named: "9-settings", in: directory)
        }
    }
}

private struct SnapshotScene: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.36, blue: 0.58), Color(red: 0.80, green: 0.55, blue: 0.60)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Rectangle()
                .fill(Color.white.opacity(0.22))
                .frame(height: viewModel.notchSize.height)
            NotchRootView(viewModel: viewModel)
        }
        .frame(width: NotchController.canvasSize.width, height: NotchController.canvasSize.height)
    }
}
