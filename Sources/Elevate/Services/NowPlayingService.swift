import AppKit

/// Media commands understood by MediaRemote (the numbers are Apple's).
enum MediaCommand: Int {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case stop = 3
    case next = 4
    case previous = 5
    case toggleShuffle = 6
    case toggleRepeat = 7
    case back15 = 12
    case skip15 = 13
}

struct NowPlayingTrack: Equatable {
    var title: String
    var artist: String
    var album: String
    var bundleID: String?
    var isPlaying: Bool
    /// Seconds; 0 when unknown (live streams).
    var duration: Double
    /// Seconds into the track at `timestamp`.
    var elapsed: Double
    var timestamp: Date
    var playbackRate: Double

    var identity: String {
        [bundleID ?? "", title, artist, album].joined(separator: "|")
    }

    /// Where playback is at `date`, worked out from the last update.
    func position(at date: Date) -> Double {
        var seconds = elapsed
        if isPlaying {
            seconds += date.timeIntervalSince(timestamp) * (playbackRate > 0 ? playbackRate : 1)
        }
        if duration > 0 { seconds = min(seconds, duration) }
        return max(seconds, 0)
    }
}

/// What Spotify is playing. Other apps (Music, browsers, ...) are ignored.
///
/// Since macOS 15.4 only Apple-signed programs may read now playing info, so
/// this runs the open-source mediaremote-adapter through the system's Perl,
/// which is allowed to. Three sources feed it:
/// - The adapter's stream follows the system's now playing app. While that is
///   Spotify it gives live updates, and play/pause/next go through it.
/// - When another app is the now playing app, `get --bundle-id` still reads
///   Spotify's own state (for example paused in the background), and controls
///   go to Spotify by AppleScript instead.
/// - Spotify announces every play, pause and track change system-wide, which
///   triggers a fresh read.
@MainActor
final class NowPlayingService: ObservableObject {
    enum Status: Equatable {
        case stopped
        case starting
        case running
        case unavailable(String)
    }

    nonisolated static let spotifyID = "com.spotify.client"

    @Published private(set) var track: NowPlayingTrack?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var artworkColor: NSColor = .white
    @Published private(set) var status: Status = .stopped
    @Published private(set) var isSpotifyRunning = false
    /// Spotify's app icon, for the open notch's header.
    @Published private(set) var spotifyIcon: NSImage?

    /// Called when the track or its playing state changes.
    var onTrackChange: (@MainActor (NowPlayingTrack?, NowPlayingTrack?) -> Void)?

    private var process: Process?
    private var oneShots: Set<Process> = []
    /// The stream's state for whichever app is the system's now playing app.
    private var streamPayload: [String: Any] = [:]
    /// True while Spotify is the system's now playing app.
    private var streamIsSpotify = false
    /// The track the current artwork belongs to.
    private var artworkIdentity: String?
    private var refreshTask: Task<Void, Never>?
    private var refreshing = false
    private var refreshAgain = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var stopping = false
    private var failures = 0

    var statusText: String {
        if case .unavailable(let reason) = status { return "Unavailable (\(reason))" }
        guard isSpotifyRunning else { return "Spotify isn't open" }
        guard let track else { return "Spotify, nothing playing" }
        return track.isPlaying ? "Spotify, playing" : "Spotify, paused"
    }

    // MARK: - Helper

    private struct Helper {
        let script: URL
        let framework: URL
    }

    private static func locateHelper() -> Helper? {
        let bundle = Bundle.main
        guard let resources = bundle.resourceURL, let frameworks = bundle.privateFrameworksURL else { return nil }
        let script = resources.appendingPathComponent("MediaRemoteAdapter/mediaremote-adapter.pl")
        let framework = frameworks.appendingPathComponent("MediaRemoteAdapter.framework")
        let files = FileManager.default
        guard files.fileExists(atPath: script.path), files.fileExists(atPath: framework.path) else { return nil }
        return Helper(script: script, framework: framework)
    }

    func start() {
        stopping = false
        watchSpotify()
        startStream()
        scheduleRefresh(after: 0)
    }

    func stop() {
        stopping = true
        process?.terminate()
        process = nil
        status = .stopped
    }

    private func startStream() {
        guard process == nil, !stopping else { return }
        guard let helper = Self.locateHelper() else {
            status = .unavailable("helper missing")
            return
        }
        status = .starting

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [helper.script.path, helper.framework.path, "stream", "--micros", "--debounce=40"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        let reader = LineReader { [weak self] line in
            guard let message = NowPlayingService.decode(line) else { return }
            onMain { [weak self] in
                self?.applyStream(diff: message.diff, payload: message.payload)
            }
        }
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else {
                reader.append(data)
            }
        }
        proc.terminationHandler = { [weak self] finished in
            let code = finished.terminationStatus
            onMain { [weak self] in
                self?.streamExited(code)
            }
        }

        do {
            try proc.run()
            process = proc
            status = .running
        } catch {
            status = .unavailable("could not start helper")
        }
    }

    private func streamExited(_ code: Int32) {
        process = nil
        streamIsSpotify = false
        guard !stopping else { return }
        failures += 1
        if failures >= 6 {
            status = .unavailable("helper keeps stopping, exit \(code)")
            return
        }
        let delay = min(30, pow(2, Double(failures)))
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            self?.startStream()
        }
    }

    // MARK: - Watching Spotify

    private func watchSpotify() {
        guard observers.isEmpty else { return }
        isSpotifyRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.spotifyID).isEmpty
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.spotifyID) {
            spotifyIcon = NSWorkspace.shared.icon(forFile: url.path)
        }

        let distributed = DistributedNotificationCenter.default()
        let playback = distributed.addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                self?.spotifyStateChanged(SpotifyState(note.userInfo))
            }
        }
        observers.append((distributed, playback))

        let workspace = NSWorkspace.shared.notificationCenter
        let launchName = NSWorkspace.didLaunchApplicationNotification
        let appKey = NSWorkspace.applicationUserInfoKey
        for name in [launchName, NSWorkspace.didTerminateApplicationNotification] {
            let observer = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    let app = note.userInfo?[appKey] as? NSRunningApplication
                    guard app?.bundleIdentifier == NowPlayingService.spotifyID else { return }
                    self?.spotifyLaunched(note.name == launchName)
                }
            }
            observers.append((workspace, observer))
        }
    }

    private func spotifyLaunched(_ launched: Bool) {
        isSpotifyRunning = launched
        if launched, spotifyIcon == nil, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.spotifyID) {
            spotifyIcon = NSWorkspace.shared.icon(forFile: url.path)
        }
        if launched {
            scheduleRefresh(after: 1)
        } else {
            clearTrack()
        }
    }

    private func spotifyStateChanged(_ state: SpotifyState) {
        isSpotifyRunning = true
        if !streamIsSpotify {
            if state.isStopped {
                clearTrack()
            } else {
                // Show the change straight away; the read below adds artwork and exact timing.
                let playing = state.isPlaying
                let quick = NowPlayingTrack(
                    title: state.name,
                    artist: state.artist,
                    album: state.album,
                    bundleID: Self.spotifyID,
                    isPlaying: playing,
                    duration: state.duration,
                    elapsed: state.position,
                    timestamp: Date(),
                    playbackRate: playing ? 1 : 0
                )
                if quick.identity != artworkIdentity { setArtwork(nil, identity: nil) }
                setTrack(quick)
            }
        }
        scheduleRefresh(after: 0.3)
    }

    // MARK: - Stream

    nonisolated private static func decode(_ line: Data) -> (diff: Bool, payload: [String: Any])? {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              (object["type"] as? String) == "data" else { return nil }
        let diff = (object["diff"] as? NSNumber)?.boolValue ?? false
        let payload = object["payload"] as? [String: Any] ?? [:]
        return (diff, payload)
    }

    private func applyStream(diff: Bool, payload incoming: [String: Any]) {
        failures = 0
        if diff {
            for (key, value) in incoming {
                if value is NSNull {
                    streamPayload.removeValue(forKey: key)
                } else {
                    streamPayload[key] = value
                }
            }
        } else {
            streamPayload = incoming
        }
        // Artwork is decoded on arrival; no need to keep the base64 around.
        let art = incoming["artworkData"]
        streamPayload.removeValue(forKey: "artworkData")

        guard Self.isSpotify(streamPayload) else {
            // Another app (or nothing) is playing. Spotify may still be paused
            // in the background, so read its own state.
            if streamIsSpotify || !diff {
                streamIsSpotify = false
                scheduleRefresh(after: 0.2)
            }
            return
        }

        streamIsSpotify = true
        isSpotifyRunning = true
        let newTrack = Self.makeTrack(from: streamPayload)
        if let art {
            setArtwork(art as? String, identity: newTrack?.identity)
        } else if newTrack?.identity != artworkIdentity {
            setArtwork(nil, identity: nil)
        }
        setTrack(newTrack)
    }

    // MARK: - Reading Spotify directly

    private func scheduleRefresh(after delay: Double) {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            }
            guard let self, !Task.isCancelled else { return }
            self.refreshSpotify()
        }
    }

    private func refreshSpotify() {
        guard !refreshing else {
            refreshAgain = true
            return
        }
        guard isSpotifyRunning else {
            clearTrack()
            return
        }
        guard let helper = Self.locateHelper() else { return }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [helper.script.path, helper.framework.path, "get", "--bundle-id=\(Self.spotifyID)", "--micros"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return
        }
        refreshing = true

        // Read while it runs: artwork is far bigger than the pipe buffer.
        let handle = pipe.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = handle.readDataToEndOfFile()
            proc.waitUntilExit()
            let entries = NowPlayingService.decodeList(data)
            onMain { [weak self] in
                self?.finishRefresh(entries)
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
            if proc.isRunning { proc.terminate() }
        }
    }

    nonisolated private static func decodeList(_ data: Data) -> [[String: Any]] {
        (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
    }

    private func finishRefresh(_ entries: [[String: Any]]) {
        refreshing = false
        defer {
            if refreshAgain {
                refreshAgain = false
                refreshSpotify()
            }
        }
        // While Spotify is the system's now playing app the stream is fresher.
        guard !streamIsSpotify else { return }
        guard let entry = entries.first(where: { ($0["title"] as? String)?.isEmpty == false }),
              let newTrack = Self.makeTrack(from: entry) else {
            if !isSpotifyRunning { clearTrack() }
            return
        }
        if let art = entry["artworkData"] as? String {
            if newTrack.identity != artworkIdentity || artwork == nil {
                setArtwork(art, identity: newTrack.identity)
            }
        } else if newTrack.identity != artworkIdentity {
            setArtwork(nil, identity: nil)
        }
        setTrack(newTrack)
    }

    // MARK: - Track state

    nonisolated private static func isSpotify(_ payload: [String: Any]) -> Bool {
        payload["bundleIdentifier"] as? String == spotifyID
            || payload["parentApplicationBundleIdentifier"] as? String == spotifyID
    }

    nonisolated private static func makeTrack(from payload: [String: Any]) -> NowPlayingTrack? {
        guard let title = payload["title"] as? String, !title.isEmpty else { return nil }
        func number(_ key: String) -> Double {
            (payload[key] as? NSNumber)?.doubleValue ?? 0
        }
        let stamp = number("timestampEpochMicros")
        return NowPlayingTrack(
            title: title,
            artist: payload["artist"] as? String ?? "",
            album: payload["album"] as? String ?? "",
            bundleID: spotifyID,
            isPlaying: (payload["playing"] as? NSNumber)?.boolValue ?? false,
            duration: number("durationMicros") / 1_000_000,
            elapsed: number("elapsedTimeMicros") / 1_000_000,
            timestamp: stamp > 0 ? Date(timeIntervalSince1970: stamp / 1_000_000) : Date(),
            playbackRate: number("playbackRate")
        )
    }

    private func setArtwork(_ base64: String?, identity: String?) {
        guard let base64,
              let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let image = NSImage(data: data) else {
            artwork = nil
            artworkColor = .white
            artworkIdentity = nil
            return
        }
        artwork = image
        artworkColor = image.vibrantAverageColor ?? .white
        artworkIdentity = identity
    }

    private func clearTrack() {
        setArtwork(nil, identity: nil)
        setTrack(nil)
    }

    private func setTrack(_ new: NowPlayingTrack?) {
        let old = track
        guard old != new else { return }
        track = new
        if old?.identity != new?.identity || old?.isPlaying != new?.isPlaying {
            onTrackChange?(old, new)
        }
    }

    // MARK: - Controls

    func send(_ command: MediaCommand) {
        if streamIsSpotify {
            runHelper(["send", String(command.rawValue)])
        } else if let verb = Self.appleScriptVerb(for: command) {
            runAppleScript("tell application \"Spotify\" to \(verb)")
        }

        // Flip the button straight away; Spotify confirms a moment later.
        guard var current = track else { return }
        switch command {
        case .togglePlayPause, .play, .pause:
            let now = Date()
            current.elapsed = current.position(at: now)
            current.timestamp = now
            current.isPlaying = command == .play ? true : command == .pause ? false : !current.isPlaying
            current.playbackRate = current.isPlaying ? 1 : 0
            setTrack(current)
        default:
            break
        }
    }

    func seek(to seconds: Double) {
        let target = max(seconds, 0)
        if streamIsSpotify {
            runHelper(["seek", String(Int64(target * 1_000_000))])
        } else {
            runAppleScript("tell application \"Spotify\" to set player position to \(String(format: "%.2f", target))")
        }
        guard var current = track else { return }
        current.elapsed = target
        current.timestamp = Date()
        setTrack(current)
    }

    func openSpotify() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.spotifyID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    private static func appleScriptVerb(for command: MediaCommand) -> String? {
        switch command {
        case .play: return "play"
        case .pause: return "pause"
        case .togglePlayPause: return "playpause"
        case .next: return "next track"
        case .previous: return "previous track"
        default: return nil
        }
    }

    private func runHelper(_ arguments: [String]) {
        guard let helper = Self.locateHelper() else { return }
        runOnce("/usr/bin/perl", [helper.script.path, helper.framework.path] + arguments)
    }

    private func runAppleScript(_ source: String) {
        guard isSpotifyRunning else { return }
        runOnce("/usr/bin/osascript", ["-e", source])
    }

    private func runOnce(_ executable: String, _ arguments: [String]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.terminationHandler = { [weak self] finished in
            onMain { [weak self] in
                _ = self?.oneShots.remove(finished)
            }
        }
        do {
            try proc.run()
            oneShots.insert(proc)
        } catch {
            // Nothing to do: the control simply has no effect.
        }
    }

    // MARK: - Previews

    func setPreview(track: NowPlayingTrack?, artwork: NSImage?) {
        self.track = track
        self.artwork = artwork
        artworkColor = artwork?.vibrantAverageColor ?? .white
        isSpotifyRunning = track != nil
        spotifyIcon = track == nil ? nil : NSImage(size: NSSize(width: 32, height: 32), flipped: false) { rect in
            NSColor(srgbRed: 0.114, green: 0.725, blue: 0.329, alpha: 1).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        status = .running
    }
}

/// What Spotify says in its system-wide "PlaybackStateChanged" announcement.
struct SpotifyState {
    var state: String
    var name: String
    var artist: String
    var album: String
    /// Seconds.
    var duration: Double
    /// Seconds.
    var position: Double

    var isPlaying: Bool { state == "Playing" }
    var isStopped: Bool { state == "Stopped" || name.isEmpty }

    init(_ info: [AnyHashable: Any]?) {
        state = info?["Player State"] as? String ?? ""
        name = info?["Name"] as? String ?? ""
        artist = info?["Artist"] as? String ?? ""
        album = info?["Album"] as? String ?? ""
        duration = ((info?["Duration"] as? NSNumber)?.doubleValue ?? 0) / 1000
        position = (info?["Playback Position"] as? NSNumber)?.doubleValue ?? 0
    }
}

/// Collects bytes from a pipe and hands over one complete line at a time.
final class LineReader: @unchecked Sendable {
    private var buffer = Data()
    private let lock = NSLock()
    private let onLine: @Sendable (Data) -> Void

    init(onLine: @escaping @Sendable (Data) -> Void) {
        self.onLine = onLine
    }

    func append(_ data: Data) {
        lock.lock()
        buffer.append(data)
        var lines: [Data] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            lines.append(buffer.subdata(in: buffer.startIndex..<newline))
            buffer.removeSubrange(buffer.startIndex...newline)
        }
        lock.unlock()
        for line in lines {
            onLine(line)
        }
    }
}
