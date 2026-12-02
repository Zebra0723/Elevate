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

/// What is playing on the Mac, from any app (Music, Spotify, browsers, ...).
///
/// Since macOS 15.4 only Apple-signed programs may read now playing info, so
/// this runs the open-source mediaremote-adapter through the system's Perl,
/// which is allowed to. The helper streams JSON lines: a full payload when the
/// track changes and diffs after that.
@MainActor
final class NowPlayingService: ObservableObject {
    enum Status: Equatable {
        case stopped
        case starting
        case running
        case unavailable(String)
    }

    @Published private(set) var track: NowPlayingTrack?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var artworkColor: NSColor = .white
    @Published private(set) var status: Status = .stopped

    /// Called when the track or its playing state changes.
    var onTrackChange: (@MainActor (NowPlayingTrack?, NowPlayingTrack?) -> Void)?

    private var process: Process?
    private var oneShots: Set<Process> = []
    private var payload: [String: Any] = [:]
    private var stopping = false
    private var failures = 0

    var statusText: String {
        switch status {
        case .stopped: return "Off"
        case .starting: return "Starting…"
        case .running: return track == nil ? "Waiting for music" : "Working"
        case .unavailable(let reason): return "Unavailable (\(reason))"
        }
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
        guard process == nil else { return }
        stopping = false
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
                self?.apply(diff: message.diff, payload: message.payload)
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
                self?.helperExited(code)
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

    func stop() {
        stopping = true
        process?.terminate()
        process = nil
        status = .stopped
    }

    private func helperExited(_ code: Int32) {
        process = nil
        guard !stopping else { return }
        failures += 1
        if failures >= 6 {
            status = .unavailable("helper keeps stopping, exit \(code)")
            return
        }
        let delay = min(30, pow(2, Double(failures)))
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            self?.start()
        }
    }

    nonisolated private static func decode(_ line: Data) -> (diff: Bool, payload: [String: Any])? {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              (object["type"] as? String) == "data" else { return nil }
        let diff = (object["diff"] as? NSNumber)?.boolValue ?? false
        let payload = object["payload"] as? [String: Any] ?? [:]
        return (diff, payload)
    }

    private func apply(diff: Bool, payload incoming: [String: Any]) {
        failures = 0
        if diff {
            for (key, value) in incoming {
                if value is NSNull {
                    payload.removeValue(forKey: key)
                } else {
                    payload[key] = value
                }
            }
        } else {
            payload = incoming
        }

        if let art = incoming["artworkData"] {
            updateArtwork(art as? String)
        } else if !diff {
            updateArtwork(nil)
        }
        // The artwork is decoded already; no need to keep the base64 around.
        payload.removeValue(forKey: "artworkData")

        rebuildTrack()
    }

    private func updateArtwork(_ base64: String?) {
        guard let base64,
              let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let image = NSImage(data: data) else {
            artwork = nil
            artworkColor = .white
            return
        }
        artwork = image
        artworkColor = image.vibrantAverageColor ?? .white
    }

    private func rebuildTrack() {
        guard let title = payload["title"] as? String, !title.isEmpty else {
            setTrack(nil)
            return
        }
        let stamp = number("timestampEpochMicros")
        setTrack(NowPlayingTrack(
            title: title,
            artist: payload["artist"] as? String ?? "",
            album: payload["album"] as? String ?? "",
            bundleID: payload["parentApplicationBundleIdentifier"] as? String
                ?? payload["bundleIdentifier"] as? String,
            isPlaying: (payload["playing"] as? NSNumber)?.boolValue ?? false,
            duration: number("durationMicros") / 1_000_000,
            elapsed: number("elapsedTimeMicros") / 1_000_000,
            timestamp: stamp > 0 ? Date(timeIntervalSince1970: stamp / 1_000_000) : Date(),
            playbackRate: number("playbackRate")
        ))
    }

    private func number(_ key: String) -> Double {
        (payload[key] as? NSNumber)?.doubleValue ?? 0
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
        run(["send", String(command.rawValue)])
        // Flip the button straight away; the helper confirms a moment later.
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
        run(["seek", String(Int64(max(seconds, 0) * 1_000_000))])
        guard var current = track else { return }
        current.elapsed = seconds
        current.timestamp = Date()
        setTrack(current)
    }

    private func run(_ arguments: [String]) {
        guard let helper = Self.locateHelper() else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [helper.script.path, helper.framework.path] + arguments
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
        status = .running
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
