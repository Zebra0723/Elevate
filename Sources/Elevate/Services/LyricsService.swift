import AppKit
import Combine
import CryptoKit

/// Synced lyrics for the Spotify song that's playing, from LRCLIB
/// (lrclib.net), a free and open lyrics database. Each song is looked up
/// once and found lyrics are kept in Caches; then playback decides which
/// line is being sung.
@MainActor
final class LyricsService: ObservableObject {
    enum State: Equatable {
        case off
        case idle
        case loading
        case found
        case notFound
        case failed
    }

    @Published private(set) var lyrics: Lyrics?
    @Published private(set) var state: State = .idle
    /// The line being sung; nil before the first line or without synced lyrics.
    @Published private(set) var index: Int?

    /// Synced lyrics came or went.
    var onAvailabilityChange: (@MainActor () -> Void)?

    /// Lines show a moment early, as they do in Spotify.
    static let leadIn = 0.3

    private let nowPlaying: NowPlayingService
    private let settings = AppSettings.shared
    private var cancellables: Set<AnyCancellable> = []
    private var key: String?
    private var fetchTask: Task<Void, Never>?
    private var timer: Timer?
    /// This session's answers, including songs with no lyrics.
    private var memory: [String: Lyrics] = [:]
    private var isPreview = false

    init(nowPlaying: NowPlayingService) {
        self.nowPlaying = nowPlaying
    }

    var hasSyncedLyrics: Bool { lyrics?.isSynced == true }

    /// The line being sung, "" for an instrumental gap, nil before the first line.
    var currentLine: String? {
        guard let index, let lines = lyrics?.lines, lines.indices.contains(index) else { return nil }
        return lines[index].text
    }

    var statusText: String {
        switch state {
        case .off: return "Off"
        case .idle: return "Waiting for a song"
        case .loading: return "Looking for lyrics…"
        case .found: return lyrics?.instrumental == true && !hasSyncedLyrics ? "Instrumental" : "Found for this song"
        case .notFound: return "No synced lyrics for this song"
        case .failed: return "Couldn't reach LRCLIB"
        }
    }

    // MARK: - Following the music

    func start() {
        guard !isPreview, cancellables.isEmpty else { return }
        nowPlaying.$track
            .receive(on: RunLoop.main)
            .sink { [weak self] track in
                MainActor.assumeIsolated { self?.trackUpdated(track) }
            }
            .store(in: &cancellables)
        settings.$lyricsEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.trackUpdated(self.nowPlaying.track)
                }
            }
            .store(in: &cancellables)
    }

    private func trackUpdated(_ track: NowPlayingTrack?) {
        guard settings.lyricsEnabled, let track, !track.title.isEmpty else {
            fetchTask?.cancel()
            key = nil
            set(nil, state: settings.lyricsEnabled ? .idle : .off)
            return
        }
        let newKey = Self.key(for: track)
        if newKey != key {
            key = newKey
            load(track, key: newKey)
        }
        updateTimer()
        tick()
    }

    private func load(_ track: NowPlayingTrack, key: String) {
        fetchTask?.cancel()
        if let known = memory[key] ?? Self.readCache(key) {
            memory[key] = known
            set(known, state: known.isSynced || known.instrumental ? .found : .notFound)
            return
        }
        set(nil, state: .loading)
        let title = track.title
        let artist = track.artist
        let album = track.album
        let duration = track.duration
        fetchTask = Task { @MainActor [weak self] in
            let result = await LyricsService.fetch(title: title, artist: artist, album: album, duration: duration)
            guard !Task.isCancelled, let self, self.key == key else { return }
            switch result {
            case .found(let lyrics):
                self.memory[key] = lyrics
                LyricsService.writeCache(lyrics, key: key)
                self.set(lyrics, state: .found)
            case .notFound:
                self.memory[key] = Lyrics(lines: [], instrumental: false)
                self.set(nil, state: .notFound)
            case .failed:
                self.set(nil, state: .failed)
                // Try again on the next play, pause or skip.
                self.key = nil
            }
        }
    }

    private func set(_ newLyrics: Lyrics?, state newState: State) {
        let had = hasSyncedLyrics
        if lyrics != newLyrics { lyrics = newLyrics }
        if state != newState { state = newState }
        index = nil
        updateTimer()
        tick()
        if had != hasSyncedLyrics { onAvailabilityChange?() }
    }

    private func updateTimer() {
        let needed = !isPreview && hasSyncedLyrics && nowPlaying.track?.isPlaying == true
        if needed, timer == nil {
            let timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            timer.tolerance = 0.05
            self.timer = timer
        } else if !needed {
            timer?.invalidate()
            timer = nil
        }
    }

    private func tick() {
        guard !isPreview else { return }
        guard let lyrics, lyrics.isSynced, let track = nowPlaying.track else {
            if index != nil { index = nil }
            return
        }
        let new = lyrics.index(at: track.position(at: Date()) + Self.leadIn)
        if new != index { index = new }
    }

    // MARK: - Previews

    func setPreview(_ lyrics: Lyrics?, at seconds: Double) {
        isPreview = true
        let had = hasSyncedLyrics
        self.lyrics = lyrics
        state = lyrics == nil ? .notFound : .found
        index = lyrics?.index(at: seconds + Self.leadIn)
        if had != hasSyncedLyrics { onAvailabilityChange?() }
    }

    // MARK: - LRCLIB

    enum FetchResult: Sendable {
        case found(Lyrics)
        case notFound
        case failed
    }

    private struct Reply {
        let status: Int?
        let json: Any?
    }

    /// Exact lookup by title, artist, album and length first, then a search
    /// with the title tidied up, in case Spotify's naming differs.
    nonisolated static func fetch(title: String, artist: String, album: String, duration: Double) async -> FetchResult {
        var exact = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        if !album.isEmpty { exact.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { exact.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        let first = await get("get", exact)
        if first.status == 200, let lyrics = LyricsData.lyrics(from: first.json), lyrics.isSynced || lyrics.instrumental {
            return .found(lyrics)
        }

        let search = [
            URLQueryItem(name: "track_name", value: LyricsData.clean(title)),
            URLQueryItem(name: "artist_name", value: LyricsData.mainArtist(artist)),
        ]
        let second = await get("search", search)
        if second.status == 200 {
            if let lyrics = LyricsData.best(from: second.json, title: title, duration: duration) {
                return .found(lyrics)
            }
            return .notFound
        }
        return first.status == 404 ? .notFound : .failed
    }

    private nonisolated static func get(_ endpoint: String, _ query: [URLQueryItem]) async -> Reply {
        guard var parts = URLComponents(string: "https://lrclib.net/api/" + endpoint) else {
            return Reply(status: nil, json: nil)
        }
        parts.queryItems = query
        // URLComponents leaves "+" alone, which servers read as a space.
        let encoded = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts.percentEncodedQuery = encoded
        guard let url = parts.url else { return Reply(status: nil, json: nil) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        request.setValue("Elevate/\(version) (macOS notch app)", forHTTPHeaderField: "User-Agent")
        guard let reply = try? await URLSession.shared.data(for: request),
              let http = reply.1 as? HTTPURLResponse else { return Reply(status: nil, json: nil) }
        return Reply(status: http.statusCode, json: try? JSONSerialization.jsonObject(with: reply.0))
    }

    // MARK: - Cache

    nonisolated static func key(for track: NowPlayingTrack) -> String {
        [track.artist, track.title, track.album, String(Int(track.duration.rounded()))].joined(separator: "|")
    }

    private nonisolated static func cacheFile(_ key: String) -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = caches
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Elevate", isDirectory: true)
            .appendingPathComponent("Lyrics", isDirectory: true)
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(String(name.prefix(32)) + ".json")
    }

    private nonisolated static func readCache(_ key: String) -> Lyrics? {
        guard let file = cacheFile(key), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Lyrics.self, from: data)
    }

    private nonisolated static func writeCache(_ lyrics: Lyrics, key: String) {
        guard let file = cacheFile(key), let data = try? JSONEncoder().encode(lyrics) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
