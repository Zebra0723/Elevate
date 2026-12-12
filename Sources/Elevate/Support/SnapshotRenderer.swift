import AppKit
import SwiftUI

/// Renders each notch state to a PNG over a fake wallpaper and menu bar.
/// Run with `Elevate --snapshot <dir>`; CI uploads the results.
@MainActor
enum SnapshotRenderer {
    static func renderAll(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        HeadphonesMotion.still = true
        // Made-up to-dos for Elevate Command and the notch; never saved.
        TodoStore.shared = SampleTodos.store()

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
            ("16-notch-todo-reminder", {
                screenshots.setPreview(sampleShots)
                viewModel.applyPreview(alert: .todo(TodoAlert(
                    id: UUID(),
                    title: "Call mum",
                    subtitle: "Due 5 pm · and 1 more · click to open",
                    more: 1,
                    symbol: "bell.badge.fill",
                    colour: Color(red: 1.0, green: 0.62, blue: 0.16)
                )), music: true)
            }),
            ("17-headphones-connected", {
                viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
                    address: "sample", name: "Bose QC Headphones", battery: 80, kind: .connected
                )), music: true)
            }),
            ("17b-headphones-low", {
                viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
                    address: "sample", name: "Bose QC Headphones", battery: 10, kind: .lowBattery
                )), music: true)
            }),
            ("17c-headphones-disconnected", {
                viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
                    address: "sample", name: "Bose QC Headphones", battery: nil, kind: .disconnected
                )), music: true)
            }),
            ("17d-headphones-no-battery-yet", {
                viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
                    address: "sample", name: "Bose QC Headphones", battery: nil, kind: .connected
                )), music: true)
            }),
            ("16b-notch-todo-added", {
                viewModel.applyPreview(alert: .todo(TodoAlert(
                    id: UUID(),
                    title: "Added: Dentist",
                    subtitle: "Friday 3:30 pm · click to see your to-dos",
                    more: 0,
                    symbol: "checkmark",
                    colour: TodoPalette.done
                )), music: true)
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
        // The tennis snapshots end on a bot that isn't connected; Elevate
        // Command's checks want the sample picks back.
        tennis.setPreview(sampleTennis)
        renderCommand(notch: viewModel, to: directory)
        renderSettingsWindow(to: directory)
        renderTodo(to: directory)
        renderHeadphones(notch: viewModel, to: directory)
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
            "todo", "to do", "todo buy milk", "call mum tomorrow 5pm", "dentist friday 3:30pm #Health",
            "remind me to pay rent every month", "essay", "what's on tomorrow", "add",
            "do laundry tomorrow", "do i have anything tomorrow", "plan party next week",
        ]
        for text in searches {
            model.setPreviewQuery(text)
            report += "\n\"\(text)\":\n"
            for item in model.results {
                report += "  [\(item.kind.rawValue)] \(item.title) — \(item.subtitle)\n"
            }
        }

        // Apple Intelligence can't run here, so it's shown as ready, with
        // answers written in for the snapshots.
        AppleIntelligence.previewStatus = .available
        defer { AppleIntelligence.previewStatus = nil }
        report += "\n\n=== with Apple Intelligence ready ===\n"
        for text in [
            "what's due this week?", "write a birthday message for my mum", "saf", "song", "explain", "screenshot",
            "call mum tomorrow 5pm", "what's on tomorrow", "plan party next week",
        ] {
            model.setPreviewQuery(text)
            report += "\n\"\(text)\":\n"
            for item in model.results {
                report += "  [\(item.kind.rawValue)] \(item.title) — \(item.subtitle)\n"
            }
        }
        report += "\n=== with text selected in Messages ===\n"
        let selection = SelectedText.preview("hey can u send me the files by tmrw, i need them for the meeting thx", app: "Messages")
        for text in ["", "short", "translate", "make it sound nicer"] {
            model.setPreviewSelection(selection)
            model.setPreviewQuery(text)
            report += "\n\"\(text)\":\n"
            for item in model.results {
                report += "  [\(item.kind.rawValue)] \(item.title) — \(item.subtitle)\n"
            }
        }
        model.setPreviewSelection(nil)
        try? report.write(to: directory.appendingPathComponent("command-report.txt"), atomically: true, encoding: .utf8)
        print("command report: \(directory.appendingPathComponent("command-report.txt").path)")

        let prompts = AIReport.ocrCheck() + "\n\n" + AIReport.prompts(notch: notch)
        try? prompts.write(to: directory.appendingPathComponent("ai-prompts.txt"), atomically: true, encoding: .utf8)
        print("ai prompts: \(directory.appendingPathComponent("ai-prompts.txt").path)")

        let size = NSSize(
            width: CommandLayout.width + 160,
            height: CommandLayout.height(rows: CommandModel.maxRows) + CommandLayout.bannerHeight + 140
        )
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

        let shots: [(String, () -> Void)] = [
            ("13-command-empty", { model.setPreviewQuery("") }),
            ("13b-command-apps", { model.setPreviewQuery("saf") }),
            ("13c-command-orders", { model.setPreviewQuery("clear") }),
            ("13d-command-calc", { model.setPreviewQuery("12*7+3") }),
            ("13e-command-tennis", { model.setPreviewQuery("tennis") }),
            ("13f-command-todo", { model.setPreviewQuery("call mum tomorrow 5pm") }),
            ("14-ai-ask", { model.setPreviewQuery("what's due this week?") }),
            ("14b-ai-answer", {
                model.setPreviewAnswer([(
                    question: "what's due this week?",
                    answer: "Three orders are due to ship this week:\n\n- **CS-1042** for Maya Patel, Scarlet BDM-040, due Thursday\n- **CS-1045** for Ava Chen, Lime Green Clear, due Friday\n- **HK-207** for Sam Okafor, a TI-84 Plus, in progress\n\nNothing is overdue. Maya's is the most urgent, so start there."
                )])
            }),
            ("14c-ai-selection", {
                model.setPreviewSelection(selection)
            }),
            ("14d-ai-rewrite", {
                model.setPreviewAnswer(
                    [(question: "Make More Professional", answer: "Hi, could you please send me the files by tomorrow? I need them for the meeting. Thank you!")],
                    replace: selection,
                    replaces: true
                )
            }),
            ("14e-ai-follow-ups", {
                model.setPreviewAnswer([
                    (question: "write a birthday message for my mum", answer: "Happy birthday, Mum! Thank you for always being there for me, for the advice I didn't know I needed and the laughs I always did. I hope today is as wonderful as you are. Love you lots!"),
                    (question: "make it funnier", answer: "Happy birthday, Mum! Thanks for raising me so well that I turned out this brilliant. Clearly I get it from you. Have the best day, eat too much cake, and remember: you're not getting older, just more vintage. Love you!"),
                ])
            }),
        ]
        for (name, setUp) in shots {
            setUp()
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
        let size = NSSize(width: SettingsView.width, height: 3650)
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

@MainActor
extension SnapshotRenderer {
    /// The To-Do panel on each page, drawn through AppKit so its fields render.
    fileprivate static func renderTodo(to directory: URL) {
        let store = SampleTodos.store()
        let model = TodoViewModel(store: store)
        model.fixedNow = SampleTodos.now
        let empty = TodoStore.preview(items: [], lists: [])
        let emptyModel = TodoViewModel(store: empty)
        emptyModel.fixedNow = SampleTodos.now

        let size = NSSize(width: TodoLayout.width + 120, height: TodoLayout.height + 100)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)

        func reset() {
            model.section = .today
            model.draft = ""
            model.expanded = nil
            model.toast = nil
            model.highlighted = nil
        }
        let essay = SampleTodos.essayID
        let shots: [(String, TodoViewModel, TodoStore, () -> Void)] = [
            ("15-todo-today", model, store, { reset() }),
            ("15b-todo-adding", model, store, {
                reset()
                model.draft = "Call grandma sunday afternoon !! #Personal"
            }),
            ("15c-todo-upcoming", model, store, {
                reset()
                model.section = .upcoming
            }),
            ("15d-todo-editing", model, store, {
                reset()
                model.expanded = essay
            }),
            ("15e-todo-list", model, store, {
                reset()
                model.section = .list(SampleTodos.health.id)
            }),
            ("15f-todo-done", model, store, {
                reset()
                model.section = .done
            }),
            ("15g-todo-toast", model, store, {
                reset()
                model.toast = TodoToast(symbol: "checkmark.circle.fill", tint: TodoPalette.done, text: "Done: Post the returns parcel", undo: .untick(essay))
            }),
            ("15h-todo-empty", emptyModel, empty, {}),
        ]
        for (name, shotModel, shotStore, setUp) in shots {
            setUp()
            let host = NSHostingView(rootView: TodoSnapshotScene(model: shotModel, store: shotStore).frame(width: size.width, height: size.height))
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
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
}

private struct TodoSnapshotScene: View {
    @ObservedObject var model: TodoViewModel
    @ObservedObject var store: TodoStore

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.36, blue: 0.58), Color(red: 0.80, green: 0.55, blue: 0.60)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            TodoView(model: model, store: store, glass: false)
                .frame(height: TodoLayout.height)
                .shadow(color: Color.black.opacity(0.35), radius: 24, y: 10)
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

@MainActor
extension SnapshotRenderer {
    /// The drawn headphones turning round, in every colour, so the 3D can be
    /// checked: one row per colour, one column per angle.
    fileprivate static func renderHeadphones(notch viewModel: NotchViewModel, to directory: URL) {
        renderTurntable(to: directory)
        renderPhoto(notch: viewModel, to: directory)
    }

    /// Choose Photo: a pretend photo (the drawing on a light backdrop) is
    /// cut out with Vision, then shown on the card. Writes what happened to
    /// headphones-photo.txt.
    private static func renderPhoto(notch viewModel: NotchViewModel, to directory: URL) {
        let backdrop = ZStack {
            LinearGradient(colors: [Color(white: 0.93), Color(white: 0.76)], startPoint: .top, endPoint: .bottom)
            HeadphonesArt(finish: .black, angle: -30)
                .padding(50)
        }
        .frame(width: 640, height: 480)
        let photoRenderer = ImageRenderer(content: backdrop)
        photoRenderer.scale = 1
        guard let photo = photoRenderer.cgImage, let photoPNG = HeadphonesPhoto.pngData(photo) else {
            print("snapshot 17f-photo-before: failed to render")
            return
        }
        let photoURL = directory.appendingPathComponent("17f-photo-before.png")
        try? photoPNG.write(to: photoURL)

        let cut = HeadphonesPhoto.cutOut(photoURL)
        let line: String
        if let cut {
            line = "cut out: background removed \(cut.removedBackground ? "yes" : "no"), \(cut.width)x\(cut.height) from 640x480"
            try? cut.png.write(to: directory.appendingPathComponent("17g-photo-cut-out.png"))
        } else {
            line = "cut out: couldn't read the photo"
        }
        print("headphones photo \(line)")
        try? (line + "\n").write(to: directory.appendingPathComponent("headphones-photo.txt"), atomically: true, encoding: .utf8)

        let picture = cut.flatMap { NSImage(data: $0.png) } ?? NSImage(cgImage: photo, size: NSSize(width: 640, height: 480))
        let settings = AppSettings.shared
        let usedPhoto = settings.headphonesUsePhoto
        settings.headphonesUsePhoto = true
        HeadphonesPhoto.shared.setPreview(picture)
        viewModel.applyPreview(alert: .headphones(HeadphonesAlert(
            address: "sample", name: "Bose QC Headphones", battery: 80, kind: .connected
        )), music: true)
        let renderer = ImageRenderer(content: SnapshotScene(viewModel: viewModel))
        renderer.scale = 2
        if let image = renderer.nsImage,
           let tiff = image.tiffRepresentation,
           let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            write(png, named: "17h-headphones-photo", in: directory)
        } else {
            print("snapshot 17h-headphones-photo: failed to render")
        }
        HeadphonesPhoto.shared.setPreview(nil)
        settings.headphonesUsePhoto = usedPhoto
    }

    private static func renderTurntable(to directory: URL) {
        let angles: [Double] = [-36, 0, 45, 90, 135, 180, 225, 300]
        let sheet = VStack(spacing: 6) {
            ForEach(HeadphonesFinish.allCases) { finish in
                HStack(spacing: 6) {
                    Text(finish.label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .frame(width: 80, alignment: .leading)
                    ForEach(angles, id: \.self) { angle in
                        HeadphonesArt(finish: finish, angle: angle)
                            .frame(width: 110, height: 110)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.black)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            print("snapshot 17e-headphones-turntable: failed to render")
            return
        }
        write(png, named: "17e-headphones-turntable", in: directory)
    }
}
