import AppKit

/// Quits other notch apps (boring.notch, Atoll, NotchNook, ...) so only Elevate
/// draws on the notch: once at launch and again whenever one starts.
@MainActor
final class NotchAppGuard {
    static let shared = NotchAppGuard()
    /// Lowercased app names, executable names or pieces of bundle IDs.
    nonisolated static let knownApps = [
        "boringnotch", "boring.notch", "theboringnotch",
        "atoll", "dynamicisland",
        "notchnook",
        "alcove",
        "dynamicnotch",
        "notchdrop",
        "mewnotch",
        "notchfree",
        "dynamiclake", "dynamic lake",
        "mediamate",
        "notchmeister",
    ]

    private var observer: NSObjectProtocol?

    func start() {
        quitOthers(in: NSWorkspace.shared.runningApplications)
        guard observer == nil else { return }
        let appKey = NSWorkspace.applicationUserInfoKey
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let app = note.userInfo?[appKey] as? NSRunningApplication else { return }
                self?.quitOthers(in: [app])
            }
        }
    }

    static func isNotchApp(_ app: NSRunningApplication) -> Bool {
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
        let bundleID = (app.bundleIdentifier ?? "").lowercased()
        guard !bundleID.hasPrefix("com.apple."), bundleID != "com.zebra0723.elevate" else { return false }
        let name = (app.localizedName ?? "").lowercased()
        let executable = app.executableURL?.lastPathComponent.lowercased() ?? ""
        let bundleName = app.bundleURL?.deletingPathExtension().lastPathComponent.lowercased() ?? ""
        return knownApps.contains { key in
            bundleID.contains(key) || name == key || executable == key || bundleName == key
        }
    }

    private func quitOthers(in apps: [NSRunningApplication]) {
        guard AppSettings.shared.quitOtherNotchApps else { return }
        for app in apps where Self.isNotchApp(app) {
            app.terminate()
            // Some ignore a polite quit, especially right after launching.
            let pid = app.processIdentifier
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                if let stillRunning = NSRunningApplication(processIdentifier: pid), !stillRunning.isTerminated {
                    stillRunning.forceTerminate()
                }
            }
        }
    }
}
