import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let args = CommandLine.arguments

    // `Elevate --snapshot <dir>` renders every notch state to PNGs and exits.
    // CI uses this so the look can be checked without a Mac.
    if let flag = args.firstIndex(of: "--snapshot") {
        let dir = flag + 1 < args.count ? args[flag + 1] : "snapshots"
        SnapshotRenderer.renderAll(to: URL(fileURLWithPath: dir, isDirectory: true))
        exit(0)
    }

    // `Elevate --orders-sample <file>` writes made-up OrderTrack data, and
    // `Elevate --orders-report [file]` prints what Elevate reads from a data
    // file (OrderTrack's own when no file is given). `--now <ISO date>` pins
    // the date so CI can compare the numbers with OrderTrack's own maths.
    let now = args.firstIndex(of: "--now")
        .flatMap { $0 + 1 < args.count ? ISO8601DateFormatter().date(from: args[$0 + 1]) : nil } ?? Date()
    if let flag = args.firstIndex(of: "--orders-sample") {
        let path = flag + 1 < args.count ? args[flag + 1] : "ordertrack-sample.json"
        do {
            try SampleOrders.jsonData(now: now).write(to: URL(fileURLWithPath: path))
            print("wrote \(path)")
        } catch {
            print("couldn't write \(path): \(error.localizedDescription)")
            exit(1)
        }
        exit(0)
    }
    if let flag = args.firstIndex(of: "--orders-report") {
        let next = flag + 1 < args.count ? args[flag + 1] : nil
        let file = next.flatMap { $0.hasPrefix("--") ? nil : URL(fileURLWithPath: $0) }
        print(OrdersReport.text(file: file, now: now))
        exit(0)
    }

    // `Elevate --todo-report --now <ISO date>` checks the to-do parser,
    // repeats and saving; it exits 1 if anything doesn't match.
    if args.contains("--todo-report") {
        let report = TodoReport.text(now: now)
        print(report.text)
        exit(report.failed == 0 ? 0 : 1)
    }

    // `Elevate --headphones-report` checks reading headphone batteries and
    // the low-battery warnings, without touching Bluetooth.
    if args.contains("--headphones-report") {
        let report = HeadphonesReport.text()
        print(report.text)
        exit(report.failed == 0 ? 0 : 1)
    }

    // `Elevate --lyrics-report <artist> <title> [album] [seconds]` looks a
    // song up on LRCLIB and prints what was found (not the words).
    if let flag = args.firstIndex(of: "--lyrics-report") {
        let rest = Array(args[(flag + 1)...].prefix { !$0.hasPrefix("--") })
        let artist = rest.count > 0 ? rest[0] : ""
        let title = rest.count > 1 ? rest[1] : ""
        let album = rest.count > 2 ? rest[2] : ""
        let duration = rest.count > 3 ? Double(rest[3]) ?? 0 : 0
        Task.detached {
            let result = await LyricsService.fetch(title: title, artist: artist, album: album, duration: duration)
            switch result {
            case .found(let lyrics):
                func clock(_ seconds: Double) -> String {
                    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
                }
                let sung = lyrics.lines.filter { !$0.text.isEmpty }
                let start = sung.first.map { clock($0.time) } ?? "-"
                let end = sung.last.map { clock($0.time) } ?? "-"
                print("found: \(lyrics.lines.count) timed lines (\(sung.count) sung, \(start) to \(end)), instrumental: \(lyrics.instrumental)")
                let middle = lyrics.index(at: (lyrics.lines.last?.time ?? 0) / 2)
                print("line at the halfway point: \(middle.map { "\($0)" } ?? "none")")
            case .notFound:
                print("not found")
            case .failed:
                print("couldn't reach LRCLIB")
            }
            exit(0)
        }
        dispatchMain()
    }

    // `Elevate --ai-report` checks Apple Intelligence: whether the model is
    // here, reading text from an image, and a tiny question if it can.
    if args.contains("--ai-report") {
        Task { @MainActor in
            print(await AIReport.live())
            exit(0)
        }
        dispatchMain()
    }

    // `Elevate --tennis-report` prints what Elevate sees of TennisTVBot.
    if args.contains("--tennis-report") {
        Task.detached {
            let result = await TennisBotService.fetch(cachedPicks: nil)
            print(TennisReport.text(result))
            exit(0)
        }
        dispatchMain()
    }

    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
    withExtendedLifetime(delegate) {}
}
