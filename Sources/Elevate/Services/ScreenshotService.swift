import AppKit
import Combine
import ImageIO

/// A screenshot Elevate caught, with a small thumbnail for the notch.
struct ScreenshotItem: Equatable, Identifiable {
    var id: String { url.path }
    let url: URL
    let date: Date
    let thumbnail: NSImage
}

/// Watches the folder macOS saves screenshots to (the Desktop unless changed
/// in ⇧⌘5 → Options) and pops each new one into the notch, ready to drag
/// into a chat. Keeps the last few for the Screenshots tab.
@MainActor
final class ScreenshotService: ObservableObject {
    enum Status: Equatable {
        case off
        case starting
        /// Watching this folder (its display name).
        case watching(String)
        /// macOS hasn't let Elevate see the folder.
        case noAccess(String)
        case missingFolder(String)
    }

    @Published private(set) var recent: [ScreenshotItem] = []
    @Published private(set) var status: Status = .off
    /// The screenshot just copied, for a moment of "Copied" feedback.
    @Published private(set) var justCopied: String?

    var onNewScreenshot: (@MainActor (ScreenshotItem) -> Void)?
    /// Opens Elevate Command and explains the screenshot there.
    var onExplain: (@MainActor (ScreenshotItem) -> Void)?

    nonisolated static let keep = 8
    nonisolated private static let imageTypes: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif"]

    private var source: DispatchSourceFileSystemObject?
    private var folder: URL?
    /// Only screenshots taken after Elevate started pop up.
    private var since = Date()
    private var seen: Set<String> = []
    private var scanTasks: [Task<Void, Never>] = []
    private var cancellables: Set<AnyCancellable> = []
    private var copiedTask: Task<Void, Never>?
    private var isPreview = false

    // MARK: - Watching

    func start() {
        guard !isPreview, cancellables.isEmpty else { return }
        AppSettings.shared.$screenshotsEnabled
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.restart() }
            }
            .store(in: &cancellables)
        // The folder may have changed in ⇧⌘5 → Options while the Mac slept.
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.checkFolder() }
            }
            .store(in: &cancellables)
    }

    /// Watches again from scratch, for a changed setting or folder.
    func restart() {
        guard !isPreview else { return }
        stopWatching()
        guard AppSettings.shared.screenshotsEnabled else {
            status = .off
            recent = []
            return
        }
        let folder = Self.screenshotFolder()
        self.folder = folder
        status = .starting
        // Opening the Desktop can show macOS's "access files in your Desktop
        // folder" question, which waits for an answer: keep it off the main thread.
        Task.detached(priority: .utility) { [weak self] in
            let fd = Darwin.open(folder.path, O_EVTONLY)
            let failure = fd < 0 ? errno : 0
            let found = fd < 0 ? [] : ScreenshotService.find(in: folder, after: .distantPast, limit: ScreenshotService.keep)
            let items = found.compactMap(ScreenshotService.makeItem)
            guard let self else {
                if fd >= 0 { Darwin.close(fd) }
                return
            }
            await self.attached(fd: fd, failure: failure, items: items, folder: folder)
        }
    }

    private func attached(fd: Int32, failure: Int32, items: [Found.Made], folder: URL) {
        guard self.folder == folder, AppSettings.shared.screenshotsEnabled, source == nil else {
            if fd >= 0 { Darwin.close(fd) }
            return
        }
        let name = FileManager.default.displayName(atPath: folder.path)
        guard fd >= 0 else {
            status = failure == ENOENT ? .missingFolder(name) : .noAccess(name)
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.folderChanged() }
        }
        source.setCancelHandler { Darwin.close(fd) }
        source.resume()
        self.source = source
        status = .watching(name)
        recent = items.map(\.item)
        seen = Set(items.map(\.item.url.path))
    }

    private func stopWatching() {
        source?.cancel()
        source = nil
        scanTasks.forEach { $0.cancel() }
        scanTasks = []
    }

    /// Watches again if the folder moved, or to retry after access was refused
    /// (it may have been allowed in System Settings since).
    private func checkFolder() {
        guard AppSettings.shared.screenshotsEnabled, !isPreview, status != .starting else { return }
        var refused = false
        if case .noAccess = status { refused = true }
        if refused || Self.screenshotFolder() != folder { restart() }
    }

    /// Something in the folder changed. macOS sets the "this is a screenshot"
    /// mark a moment after the file appears, so look twice.
    private func folderChanged() {
        scanTasks.forEach { $0.cancel() }
        scanTasks = [0.5, 2.0].map { delay in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.scanForNew()
            }
        }
    }

    private func scanForNew() {
        guard let folder else { return }
        let since = self.since
        let seen = self.seen
        Task.detached(priority: .userInitiated) { [weak self] in
            let found = ScreenshotService.find(in: folder, after: since, limit: ScreenshotService.keep)
                .filter { !seen.contains($0.url.path) }
            let made = found.compactMap(ScreenshotService.makeItem)
            let gone = Set(seen.filter { !FileManager.default.fileExists(atPath: $0) })
            await self?.add(made, gone: gone)
        }
    }

    private func add(_ made: [Found.Made], gone: Set<String>) {
        if !gone.isEmpty {
            recent.removeAll { gone.contains($0.url.path) }
        }
        let fresh = made.map(\.item).filter { !seen.contains($0.url.path) }
        guard !fresh.isEmpty else { return }
        fresh.forEach { seen.insert($0.url.path) }
        recent = Array((fresh + recent).sorted { $0.date > $1.date }.prefix(Self.keep))
        if let newest = fresh.max(by: { $0.date < $1.date }) {
            onNewScreenshot?(newest)
        }
    }

    // MARK: - Actions

    /// Copies the image (for pasting into chats) and the file (for Finder).
    func copy(_ item: ScreenshotItem) {
        let board = NSPasteboard.general
        board.clearContents()
        var objects: [NSPasteboardWriting] = [item.url as NSURL]
        if let image = NSImage(contentsOf: item.url) { objects.insert(image, at: 0) }
        board.writeObjects(objects)
        flashCopied(item)
    }

    /// Copies the words in the screenshot, read on this Mac.
    func copyText(_ item: ScreenshotItem) {
        let url = item.url
        Task { @MainActor [weak self] in
            let text = await Task.detached(priority: .userInitiated) { ScreenText.read(url) }.value
            guard let text else {
                NSSound.beep()
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            self?.flashCopied(item)
        }
    }

    /// Copies it and opens claude.ai, ready to paste with ⌘V. Uses your
    /// claude.ai account, so it costs nothing extra.
    func askClaude(_ item: ScreenshotItem) {
        copy(item)
        if let url = URL(string: "https://claude.ai/new") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Set by the app: explains a screenshot with Apple Intelligence in
    /// Elevate Command.
    var canExplain: Bool { onExplain != nil && AppleIntelligence.canOffer && AppSettings.shared.aiEnabled }

    func explain(_ item: ScreenshotItem) {
        onExplain?(item)
    }

    private func flashCopied(_ item: ScreenshotItem) {
        justCopied = item.id
        copiedTask?.cancel()
        copiedTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            self?.justCopied = nil
        }
        Haptics.tap()
    }

    func open(_ item: ScreenshotItem) {
        NSWorkspace.shared.open(item.url)
    }

    func reveal(_ item: ScreenshotItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func trash(_ item: ScreenshotItem) {
        guard !isPreview else { return }
        do {
            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            recent.removeAll { $0.id == item.id }
        } catch {
            NSSound.beep()
        }
    }

    func openFolder() {
        NSWorkspace.shared.open(folder ?? Self.screenshotFolder())
    }

    /// System Settings → Privacy & Security → Files and Folders.
    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
            NSWorkspace.shared.open(url)
        }
    }

    var statusText: String {
        switch status {
        case .off: return "Off"
        case .starting: return "Starting…"
        case .watching(let name): return "Watching \(name)"
        case .noAccess(let name): return "Elevate isn't allowed to see \(name)"
        case .missingFolder(let name): return "The screenshot folder (\(name)) is missing"
        }
    }

    // MARK: - Previews

    func setPreview(_ items: [ScreenshotItem], status: Status = .watching("Desktop")) {
        isPreview = true
        recent = items
        self.status = status
    }

    // MARK: - Files

    /// Where macOS saves screenshots: the folder picked in ⇧⌘5 → Options,
    /// or the Desktop.
    nonisolated static func screenshotFolder() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        if let custom, !custom.isEmpty {
            let path = (custom as NSString).expandingTildeInPath
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return home.appendingPathComponent("Desktop", isDirectory: true)
    }

    struct Found: Sendable {
        let url: URL
        let date: Date

        struct Made {
            let item: ScreenshotItem
        }
    }

    /// Screenshots in `folder` made after `date`, newest first.
    nonisolated static func find(in folder: URL, after date: Date, limit: Int) -> [Found] {
        let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return [] }
        var found: [Found] = []
        for file in files where imageTypes.contains(file.pathExtension.lowercased()) {
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  let created = values.creationDate, created > date,
                  isScreenshot(file) else { continue }
            found.append(Found(url: file, date: created))
        }
        return Array(found.sorted { $0.date > $1.date }.prefix(limit))
    }

    /// macOS marks screenshots with an extended attribute; the name is a
    /// fallback for files copied without it.
    nonisolated static func isScreenshot(_ file: URL) -> Bool {
        let marked = file.withUnsafeFileSystemRepresentation { path -> Bool in
            guard let path else { return false }
            return getxattr(path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) >= 0
        }
        if marked { return true }
        let name = file.lastPathComponent
        return name.hasPrefix("Screenshot ") || name.hasPrefix("Screen Shot ") || name.hasPrefix("CleanShot ")
    }

    /// A small thumbnail, read without loading the whole image.
    nonisolated static func makeItem(_ found: Found) -> Found.Made? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 520,
        ]
        guard let source = CGImageSourceCreateWithURL(found.url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let thumbnail = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        return Found.Made(item: ScreenshotItem(url: found.url, date: found.date, thumbnail: thumbnail))
    }
}
