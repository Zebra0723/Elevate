import AppKit
import SwiftUI

/// What the notch is showing. Exactly one at a time, picked by `NotchViewModel.mode`.
enum NotchMode: Equatable {
    /// Same size as the camera housing, so it is invisible.
    case idle
    /// The pointer is on the notch: it swells a little.
    case peek
    /// A live activity (music) widens the notch sideways.
    case compact
    /// A short pop-up such as "Charging".
    case alert
    /// Dropped down into the full panel.
    case expanded
}

enum NotchAlert: Equatable {
    case pluggedIn(percent: Int)
    case unplugged(percent: Int)
    case fullyCharged
    case lowBattery(percent: Int)
    /// A new song started: shows its title under the camera for a moment.
    case nowPlaying(title: String, artist: String)

    var isNowPlaying: Bool {
        if case .nowPlaying = self { return true }
        return false
    }
}

@MainActor
final class NotchViewModel: ObservableObject {
    let nowPlaying: NowPlayingService
    let battery: BatteryService

    /// Size of the hardware notch, or of the stand-in on screens without one.
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var hasPhysicalNotch = true

    @Published private(set) var isHovering = false
    @Published private(set) var isExpanded = false
    @Published private(set) var alert: NotchAlert?
    @Published private(set) var musicActive = false

    private var hoverTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var musicIdleTask: Task<Void, Never>?

    init(nowPlaying: NowPlayingService, battery: BatteryService) {
        self.nowPlaying = nowPlaying
        self.battery = battery
        nowPlaying.onTrackChange = { [weak self] old, new in
            self?.trackChanged(old: old, new: new)
        }
        battery.onEvent = { [weak self] event in
            self?.batteryEvent(event)
        }
    }

    // MARK: - State

    var mode: NotchMode {
        if isExpanded { return .expanded }
        if alert != nil { return .alert }
        if musicActive { return .compact }
        if isHovering { return .peek }
        return .idle
    }

    /// On screens without a notch there is nothing to cover when idle.
    var isShapeVisible: Bool {
        hasPhysicalNotch || mode != .idle
    }

    // MARK: - Geometry

    /// Size of the black body, not counting the outward curves at the top.
    var bodySize: CGSize {
        let notch = notchSize
        switch mode {
        case .idle:
            return notch
        case .peek:
            return CGSize(width: notch.width + 18, height: notch.height + 6)
        case .compact:
            let width = notch.width + 2 * compactSideWidth
            return isHovering
                ? CGSize(width: width + 14, height: notch.height + 4)
                : CGSize(width: width, height: notch.height)
        case .alert:
            if alert?.isNowPlaying == true {
                return CGSize(width: max(notch.width + 2 * 84, 350), height: notch.height + 42)
            }
            return CGSize(width: notch.width + 2 * alertSideWidth, height: notch.height)
        case .expanded:
            return CGSize(width: max(notch.width + 2 * 180, 560), height: notch.height + 158)
        }
    }

    var compactSideWidth: CGFloat { notchSize.height + 12 }
    var alertSideWidth: CGFloat { 112 }

    var topRadius: CGFloat {
        switch mode {
        case .idle: return 0
        case .expanded: return 14
        default: return 8
        }
    }

    var bottomRadius: CGFloat {
        switch mode {
        case .idle: return 10
        case .peek, .compact: return 13
        case .alert: return alert?.isNowPlaying == true ? 22 : 13
        case .expanded: return 32
        }
    }

    /// Opening bounces a little; everything else settles quickly.
    var animation: Animation {
        switch mode {
        case .expanded: return .spring(response: 0.46, dampingFraction: 0.72)
        case .alert, .compact: return .spring(response: 0.42, dampingFraction: 0.76)
        case .idle, .peek: return .spring(response: 0.34, dampingFraction: 0.88)
        }
    }

    // MARK: - Interaction

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        hoverTask?.cancel()

        if hovering {
            guard Prefs.openOnHover, !isExpanded, NSEvent.pressedMouseButtons == 0 else { return }
            let delay = Prefs.hoverDelay
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                guard let self, !Task.isCancelled, self.isHovering else { return }
                self.open()
            }
        } else if isExpanded {
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, !Task.isCancelled, !self.isHovering else { return }
                // Don't snap shut in the middle of dragging the progress bar.
                if NSEvent.pressedMouseButtons != 0 {
                    while NSEvent.pressedMouseButtons != 0, !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    guard !Task.isCancelled, !self.isHovering else { return }
                }
                self.close()
            }
        }
    }

    func handleTap() {
        if !isExpanded { open() }
    }

    func open() {
        guard !isExpanded else { return }
        hoverTask?.cancel()
        isExpanded = true
        Haptics.tap()
    }

    func close() {
        isExpanded = false
    }

    // MARK: - Activities

    func show(_ newAlert: NotchAlert, for seconds: Double = 2.6) {
        guard !isExpanded else { return }
        alert = newAlert
        alertTask?.cancel()
        alertTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
            guard let self, !Task.isCancelled else { return }
            self.alert = nil
        }
    }

    private func trackChanged(old: NowPlayingTrack?, new track: NowPlayingTrack?) {
        musicIdleTask?.cancel()
        if let track, track.isPlaying {
            musicActive = true
            // A different song (not just play after pause): show what it is.
            if track.identity != old?.identity {
                show(.nowPlaying(title: track.title, artist: track.artist), for: 3.2)
            }
        } else if musicActive {
            // Keep the activity around briefly after pausing, like iPhone does.
            musicIdleTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(6))
                guard let self, !Task.isCancelled else { return }
                if self.nowPlaying.track?.isPlaying != true {
                    self.musicActive = false
                }
            }
        }
    }

    private func batteryEvent(_ event: BatteryEvent) {
        switch event {
        case .pluggedIn(let percent): show(.pluggedIn(percent: percent))
        case .unplugged(let percent): show(.unplugged(percent: percent))
        case .fullyCharged: show(.fullyCharged)
        case .low(let percent): show(.lowBattery(percent: percent), for: 4)
        }
    }

    // MARK: - Previews

    /// Puts the notch into a given state for snapshot rendering.
    func applyPreview(hovering: Bool = false, expanded: Bool = false, alert: NotchAlert? = nil, music: Bool = false) {
        isHovering = hovering
        isExpanded = expanded
        self.alert = alert
        musicActive = music
    }
}
