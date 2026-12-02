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
        let orders = OrderTrackService()
        let sampleOrders = SampleOrders.summary()
        orders.setPreview(sampleOrders)
        let tennis = TennisBotService()
        let sampleTennis = SampleTennis.summary()
        tennis.setPreview(sampleTennis)
        let lyrics = LyricsService(nowPlaying: nowPlaying)
        lyrics.setPreview(nil, at: 0)
        let screenshots = ScreenshotService()
        let sampleShots = SampleShots.items()
        screenshots.setPreview(sampleShots)
        let viewModel = NotchViewModel(
            nowPlaying: nowPlaying,
            battery: battery,
            orders: orders,
            tennis: tennis,
            lyrics: lyrics,
            screenshots: screenshots
        )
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
            ("8-expanded-orders", {
                nowPlaying.setPreview(track: track, artwork: artwork)
                viewModel.applyPreview(hovering: true, expanded: true, music: true, tab: .orders)
            }),
            ("8b-new-order", {
                if let order = sampleOrders.recent.first {
                    viewModel.applyPreview(alert: .newOrder(order, count: 1), music: true)
                }
            }),
            ("8c-order-reminder", {
                let due = sampleOrders.attention.filter(\.remind)
                if let first = due.first {
                    viewModel.applyPreview(alert: .orderReminder(first, more: due.count - 1), music: true)
                }
            }),
            ("8d-orders-comet-closed", {
                orders.setPreview(sampleOrders, appRunning: false)
                viewModel.applyPreview(hovering: true, expanded: true, tab: .orders)
            }),
            ("8e-orders-missing", {
                orders.setPreview(nil, status: .notFound)
                viewModel.applyPreview(hovering: true, expanded: true, tab: .orders)
            }),
            ("10-expanded-tennis", {
                orders.setPreview(sampleOrders)
                viewModel.applyPreview(hovering: true, expanded: true, music: true, tab: .tennis)
            }),
            ("10b-tennis-picks", {
                if let picks = sampleTennis.picks {
                    viewModel.applyPreview(alert: .tennisPicks(picks), music: true)
                }
            }),
            ("10c-tennis-failure", {
                viewModel.applyPreview(alert: .tennisFailure(SampleTennis.failedRun()), music: true)
            }),
            ("10d-tennis-not-connected", {
                tennis.setPreview(nil, status: .notConnected)
                viewModel.applyPreview(hovering: true, expanded: true, tab: .tennis)
            }),
            ("3c-compact-lyrics", {
                nowPlaying.setPreview(track: track, artwork: artwork)
                lyrics.setPreview(SampleMusic.lyrics(), at: track.elapsed)
                viewModel.applyPreview(music: true)
            }),
            ("6b-expanded-lyrics", {
                viewModel.applyPreview(hovering: true, expanded: true, music: true)
            }),
            ("3d-compact-lyrics-gap", {
                lyrics.setPreview(SampleMusic.lyrics(), at: 40)
                viewModel.applyPreview(music: true)
            }),
            ("12-screenshot-pop", {
                viewModel.applyPreview(alert: .screenshot(sampleShots[0]), music: true)
            }),
            ("12b-expanded-screenshots", {
                viewModel.applyPreview(hovering: true, expanded: true, music: true, tab: .screenshots)
            }),
            ("12c-screenshots-no-access", {
                screenshots.setPreview([], status: .noAccess("Desktop"))
                viewModel.applyPreview(hovering: true, expanded: true, tab: .screenshots)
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

        nowPlaying.setPreview(track: track, artwork: artwork)
        screenshots.setPreview(sampleShots)
        renderCommand(notch: viewModel, to: directory)
        renderSettingsWindow(to: directory)
    }

    /// Elevate Command over a wallpaper, drawn through AppKit so the search
    /// field renders. Also writes command-report.txt with what each search finds.
    private static func renderCommand(notch: NotchViewModel, to directory: URL) {
        let model = CommandModel(notch: notch)
        model.loadAppsNow()

        var report = "apps found: \(model.appCount)\n"
        let searches = [
            "", "saf", "term", "sys set", "clear", "maya", "hack", "tennis", "screenshot", "dark", "sleep",
            "12*7+3", "2^10", "(3 + 4) x 2", "15% * 80", "1,250 / 4", "-5+2", "10/0", "2024", "zzqqxx",
        ]
        for text in searches {
            model.setPreviewQuery(text)
            report += "\n\"\(text)\":\n"
            for item in model.results {
                report += "  [\(item.kind.rawValue)] \(item.title) — \(item.subtitle)\n"
            }
        }
        try? report.write(to: directory.appendingPathComponent("command-report.txt"), atomically: true, encoding: .utf8)
        print("command report: \(directory.appendingPathComponent("command-report.txt").path)")

        let size = NSSize(width: CommandLayout.width + 160, height: CommandLayout.height(rows: CommandModel.maxRows) + 140)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: CommandSnapshotScene(model: model).frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host

        let shots: [(String, String)] = [
            ("13-command-empty", ""),
            ("13b-command-apps", "saf"),
            ("13c-command-orders", "clear"),
            ("13d-command-calc", "12*7+3"),
            ("13e-command-tennis", "tennis"),
        ]
        for (name, text) in shots {
            model.setPreviewQuery(text)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                print("snapshot \(name): failed to render")
                continue
            }
            host.cacheDisplay(in: host.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                write(png, named: name, in: directory)
            }
        }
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
        let size = NSSize(width: SettingsView.width, height: 3000)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        // A not-yet-connected tennis bot, so the token rows show.
        let tennis = TennisBotService()
        tennis.setPreview(nil, status: .notConnected)
        let shots = ScreenshotService()
        shots.setPreview([])
        let host = NSHostingView(rootView: SettingsView(liveTennis: tennis, liveShots: shots).frame(width: size.width, height: size.height))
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

private struct CommandSnapshotScene: View {
    @ObservedObject var model: CommandModel

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.36, blue: 0.58), Color(red: 0.80, green: 0.55, blue: 0.60)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            CommandView(model: model, glass: false)
                .shadow(color: Color.black.opacity(0.35), radius: 24, y: 10)
                .padding(.top, 50)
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
