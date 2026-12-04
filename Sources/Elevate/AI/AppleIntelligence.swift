import AppKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence's on-device model (the Foundation Models framework,
/// macOS 26 and later). Free, private, and works offline: nothing is sent
/// anywhere.
@MainActor
enum AppleIntelligence {
    enum Status: Equatable {
        case available
        /// Switched off in System Settings → Apple Intelligence & Siri.
        case notEnabled
        /// Still downloading, or getting ready after being switched on.
        case notReady
        /// This Mac can't run it.
        case notEligible
        /// macOS is older than 26.
        case needsNewerMacOS
        case unavailable
    }

    static var status: Status {
        if let previewStatus { return previewStatus }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                if reason == .appleIntelligenceNotEnabled { return .notEnabled }
                if reason == .modelNotReady { return .notReady }
                if reason == .deviceNotEligible { return .notEligible }
                return .unavailable
            }
        }
        return .needsNewerMacOS
        #else
        return .unavailable
        #endif
    }

    /// For snapshots, where the model can't run.
    static var previewStatus: Status?

    static var isAvailable: Bool { status == .available }

    /// Whether it's worth offering at all on this Mac.
    static var canOffer: Bool {
        switch status {
        case .available, .notEnabled, .notReady: return true
        case .notEligible, .needsNewerMacOS, .unavailable: return false
        }
    }

    static var statusText: String {
        switch status {
        case .available: return "Ready, on this Mac"
        case .notEnabled: return "Switched off in System Settings"
        case .notReady: return "Getting ready (downloading)"
        case .notEligible: return "This Mac can't run Apple Intelligence"
        case .needsNewerMacOS: return "Needs macOS 26 or later"
        case .unavailable: return "Not available"
        }
    }

    static func openSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.Siri-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.speech",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }
}

/// Why an answer didn't come, in words for the answer box.
enum AIFailure: LocalizedError {
    case unavailable(String)
    case tooLong
    case declined
    case language
    case busy
    case other(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let status): return "Apple Intelligence isn't ready (\(status.lowercased())). Check System Settings → Apple Intelligence & Siri."
        case .tooLong: return "That's more than Apple Intelligence can take in at once. Try a shorter question or less text."
        case .declined: return "Apple Intelligence won't answer that one. Try Ask Claude instead."
        case .language: return "Apple Intelligence doesn't support that language yet."
        case .busy: return "Apple Intelligence is busy. Try again in a moment."
        case .other(let message): return message
        }
    }
}

/// One conversation with the on-device model. It remembers earlier
/// questions, so follow-ups work.
@MainActor
final class AIChat {
    let instructions: String
    /// A LanguageModelSession on macOS 26 and later.
    private var session: AnyObject?

    init(instructions: String) {
        self.instructions = instructions
    }

    /// Asks, calling `update` with the whole answer so far as it's written.
    func send(_ prompt: String, update: @escaping @MainActor (String) -> Void) async throws -> String {
        guard AppleIntelligence.isAvailable, AppleIntelligence.previewStatus == nil else {
            throw AIFailure.unavailable(AppleIntelligence.statusText)
        }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session: LanguageModelSession
            if let existing = self.session as? LanguageModelSession {
                session = existing
            } else {
                session = LanguageModelSession(instructions: instructions)
                self.session = session
            }
            do {
                var text = ""
                for try await snapshot in session.streamResponse(to: prompt) {
                    try Task.checkCancellation()
                    text = snapshot.content
                    update(text)
                }
                return text
            } catch let error as LanguageModelSession.GenerationError {
                throw Self.failure(for: error)
            }
        }
        #endif
        throw AIFailure.unavailable(AppleIntelligence.statusText)
    }

    /// Loads the model ahead of a question that's probably coming.
    func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), AppleIntelligence.isAvailable, AppleIntelligence.previewStatus == nil {
            let session = (self.session as? LanguageModelSession) ?? LanguageModelSession(instructions: instructions)
            self.session = session
            session.prewarm()
        }
        #endif
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func failure(for error: LanguageModelSession.GenerationError) -> AIFailure {
        switch error {
        case .exceededContextWindowSize:
            return .tooLong
        case .guardrailViolation, .refusal:
            return .declined
        case .unsupportedLanguageOrLocale:
            return .language
        case .rateLimited, .concurrentRequests:
            return .busy
        case .assetsUnavailable:
            return .unavailable("Still getting ready")
        default:
            return .other(error.localizedDescription)
        }
    }
    #endif
}
