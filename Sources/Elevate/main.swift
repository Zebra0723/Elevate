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

    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
    withExtendedLifetime(delegate) {}
}
