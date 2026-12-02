import AppKit

/// User settings, stored in UserDefaults.
enum Prefs {
    private static var defaults: UserDefaults { .standard }

    /// Open the notch when the pointer rests on it, instead of only on click.
    static var openOnHover: Bool {
        get { defaults.object(forKey: "openOnHover") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "openOnHover") }
    }

    /// Seconds the pointer must rest on the notch before it opens.
    static var hoverDelay: Double {
        get { defaults.object(forKey: "hoverDelay") as? Double ?? 0.25 }
        set { defaults.set(newValue, forKey: "hoverDelay") }
    }

    /// Quit boring.notch, Atoll and other notch apps so only Elevate uses the notch.
    static var quitOtherNotchApps: Bool {
        get { defaults.object(forKey: "quitOtherNotchApps") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "quitOtherNotchApps") }
    }

    static var haptics: Bool {
        get { defaults.object(forKey: "haptics") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "haptics") }
    }
}

enum Haptics {
    @MainActor
    static func tap() {
        guard Prefs.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

/// Runs `body` on the main actor, in the order calls were made, from any thread.
func onMain(_ body: @escaping @MainActor () -> Void) {
    DispatchQueue.main.async {
        MainActor.assumeIsolated(body)
    }
}
