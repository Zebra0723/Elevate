import AppKit
import SwiftUI

/// One question and its answer in Elevate Command's answer view.
struct AIExchange: Identifiable, Equatable {
    let id: Int
    let question: String
    var answer = ""
    var error: String?
    var done = false
}

/// Apple Intelligence in Elevate Command: asking questions, changing
/// selected text, and the ready-made requests (song, tennis, orders,
/// screenshot). Everything runs on this Mac.
extension CommandModel {
    var inAnswerMode: Bool { !exchanges.isEmpty }

    /// Switched on in Customise, and a Mac that can run it.
    var offersAI: Bool { settings.aiEnabled && AppleIntelligence.canOffer }

    var showsSelectionBanner: Bool { selectedText != nil && !inAnswerMode }

    /// The finished answer ↩ copies or puts in place.
    var latestAnswer: String? {
        guard let last = exchanges.last, last.done, last.error == nil, !last.answer.isEmpty else { return nil }
        return last.answer
    }

    var canReplaceSelection: Bool { replaceTarget?.canReplace == true }

    /// Whether ↩ (rather than ⌘↩) puts the answer in place of the selection.
    var returnReplaces: Bool { canReplaceSelection && answerReplaces }

    // MARK: - Rows

    func aiAskItem(_ text: String) -> CommandItem {
        let status = AppleIntelligence.status
        let subtitle: String
        switch status {
        case .available:
            if let selectedText {
                subtitle = "About the text you selected" + (selectedText.appName.map { " in \($0)" } ?? "")
            } else {
                subtitle = "Apple Intelligence · free, private, on this Mac"
            }
        case .notEnabled:
            subtitle = "Switch on Apple Intelligence in System Settings first"
        case .notReady:
            subtitle = "Apple Intelligence is still getting ready"
        default:
            subtitle = AppleIntelligence.statusText
        }
        let title = selectedText != nil ? "“\(text)”" : "Ask “\(text)”"
        return CommandItem(
            id: "ai.ask",
            title: title,
            subtitle: subtitle,
            icon: .intelligence("apple.intelligence"),
            kind: .ai,
            closes: false
        ) { [weak self] in
            guard let self else { return }
            if status == .notEnabled {
                self.onClose?()
                AppleIntelligence.openSettings()
            } else if let selected = self.selectedText {
                self.ask(text, instructions: AIPrompts.writer, replace: selected, replaces: false) {
                    AIPrompts.textRequest(text, text: selected.text)
                }
            } else {
                let notch = self.notch
                self.ask(text, instructions: AIPrompts.assistant) {
                    AIPrompts.question(text, notch: notch)
                }
            }
        }
    }

    func textActionItems(_ selected: SelectedText) -> [CommandItem] {
        AIPrompts.TextAction.allCases.map { action in
            CommandItem(
                id: "text." + action.rawValue,
                title: action.title,
                subtitle: action.detail,
                icon: .intelligence(action.symbol),
                kind: .ai,
                keywords: action.keywords,
                closes: false
            ) { [weak self] in
                self?.ask(action.title, instructions: AIPrompts.writer, replace: selected, replaces: action.replaces) {
                    AIPrompts.textRequest(action.instruction, text: selected.text)
                }
            }
        }
    }

    /// Song, tennis, orders and screenshot, explained.
    func aiActionItems() -> [CommandItem] {
        var items: [CommandItem] = []
        let notch = self.notch
        if let track = notch.nowPlaying.track {
            items.append(CommandItem(
                id: "ai.song",
                title: "What's This Song About?",
                subtitle: [track.title, track.artist].filter { !$0.isEmpty }.joined(separator: " · "),
                icon: .intelligence("music.note"),
                kind: .ai,
                keywords: ["song meaning", "meaning", "lyrics", "about this song", "music"],
                closes: false
            ) { [weak self] in
                self?.ask("What's “\(track.title)” about?", instructions: AIPrompts.assistant) {
                    AIPrompts.songRequest(track, lyrics: notch.lyrics.lyrics)
                }
            })
        }
        if settings.tennisEnabled, let tennis = notch.tennis.summary, let picks = tennis.picks {
            items.append(CommandItem(
                id: "ai.tennis",
                title: "Explain My Tennis Picks",
                subtitle: "\(picks.competition) · \(picks.picks.count) picks",
                icon: .intelligence("tennisball.fill"),
                kind: .ai,
                keywords: ["tennis", "picks", "explain", "predictions", "bot"],
                closes: false
            ) { [weak self] in
                self?.ask("Explain my tennis picks", instructions: AIPrompts.assistant) {
                    AIPrompts.tennisRequest(tennis)
                }
            })
        }
        if settings.ordersEnabled, let summary = notch.orders.summary {
            items.append(CommandItem(
                id: "ai.orders",
                title: "Summarise My Orders",
                subtitle: "What's due, what's late, what to do today",
                icon: .intelligence("shippingbox.fill"),
                kind: .ai,
                keywords: ["orders", "summary", "summarise", "summarize", "today", "due", "late"],
                closes: false
            ) { [weak self] in
                self?.ask("Summarise my orders", instructions: AIPrompts.assistant) {
                    AIPrompts.ordersRequest(summary)
                }
            })
        }
        if settings.screenshotsEnabled, let latest = notch.screenshots.recent.first {
            items.append(CommandItem(
                id: "ai.screenshot",
                title: "Explain Latest Screenshot",
                subtitle: "Reads it, then explains it · taken \(TennisBotData.ago(latest.date))",
                icon: .intelligence("camera.viewfinder"),
                kind: .ai,
                keywords: ["screenshot", "explain", "error", "what is this", "read"],
                closes: false
            ) { [weak self] in
                self?.explainScreenshot(latest)
            })
        }
        return items
    }

    /// Reading text from the latest screenshot, and handing it to Claude.
    /// No Apple Intelligence needed.
    func screenshotItems() -> [CommandItem] {
        let shots = notch.screenshots
        guard settings.screenshotsEnabled, let latest = shots.recent.first else { return [] }
        return [
            CommandItem(
                id: "action.screenshotText",
                title: "Copy Text from Latest Screenshot",
                subtitle: "Reads the words in it, on this Mac",
                icon: .symbol("text.viewfinder", Color(red: 0.4, green: 0.6, blue: 1.0)),
                kind: .action,
                keywords: ["screenshot", "copy text", "ocr", "text", "read"]
            ) { shots.copyText(latest) },
            CommandItem(
                id: "web.claudeScreenshot",
                title: "Ask Claude About Latest Screenshot",
                subtitle: "Copies it and opens claude.ai: then press ⌘V",
                icon: .symbol("sparkles", Color(red: 0.85, green: 0.47, blue: 0.34)),
                kind: .web,
                keywords: ["claude", "screenshot", "ask", "explain"]
            ) { shots.askClaude(latest) },
        ]
    }

    /// Questions and instructions, as opposed to app names: these put Apple
    /// Intelligence at the top of the list.
    static func looksLikeQuestion(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        if lower.hasSuffix("?") { return true }
        let words = lower.split(separator: " ")
        if words.count >= 4 { return true }
        guard let first = words.first, words.count >= 2 else { return false }
        return questionStarts.contains(String(first))
    }

    private static let questionStarts: Set<String> = [
        "what", "what's", "whats", "why", "how", "who", "when", "where", "which", "is", "are", "can", "could",
        "should", "would", "will", "do", "does", "did", "write", "draft", "explain", "tell", "give", "summarise",
        "summarize", "translate", "help", "list", "suggest", "plan", "compare", "define", "describe", "ideas",
    ]

    // MARK: - Asking

    /// Starts a fresh answer. `prompt` makes the text to send (it may read a
    /// screenshot first); nil means there was nothing to send.
    func ask(
        _ title: String,
        instructions: String,
        replace target: SelectedText? = nil,
        replaces: Bool = false,
        prompt: @escaping @MainActor () async -> String?
    ) {
        if !inAnswerMode { queryBeforeAnswer = query }
        aiTask?.cancel()
        if let warmChat, warmChat.instructions == instructions {
            chat = warmChat
        } else {
            chat = AIChat(instructions: instructions)
        }
        warmChat = nil
        replaceTarget = target
        answerReplaces = replaces
        exchanges = []
        send(title, prompt: prompt)
    }

    /// Typed in the answer view and sent with ↩: carries on the chat.
    func askFollowUp() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !answering else { return }
        if chat == nil { chat = AIChat(instructions: AIPrompts.assistant) }
        let notch = self.notch
        let withFacts = chat?.instructions == AIPrompts.assistant
        // The new text replaces the selection only for a ready-made rewrite.
        send(text) {
            withFacts ? AIPrompts.followUp(text, notch: notch) : text
        }
    }

    func stopAnswering() {
        aiTask?.cancel()
    }

    /// Back to the search, with what was typed before.
    func leaveAnswerMode() {
        let previous = queryBeforeAnswer
        resetAnswers()
        query = previous
        update()
        focus()
    }

    func resetAnswers() {
        aiTask?.cancel()
        aiTask = nil
        chat = nil
        answering = false
        replaceTarget = nil
        answerReplaces = false
        exchanges = []
    }

    /// ↩ in the answer view: puts the answer in place of the selection or
    /// copies it, then closes. ⌘↩ does the other one.
    func finishAnswer(commandHeld: Bool) {
        guard let answer = latestAnswer else { return }
        let text = Self.plain(answer)
        if returnReplaces != commandHeld, let target = replaceTarget, target.canReplace {
            onClose?()
            if target.replace(with: text) {
                Haptics.tap()
            } else {
                Self.copy(text)
            }
        } else {
            Self.copy(text)
            Haptics.tap()
            onClose?()
        }
    }

    func explainScreenshot(_ item: ScreenshotItem) {
        let url = item.url
        ask("Explain my latest screenshot", instructions: AIPrompts.assistant) {
            let text = await Task.detached(priority: .userInitiated) { ScreenText.read(url) }.value
            guard let text else { return nil }
            return AIPrompts.screenshotRequest(text)
        }
    }

    /// Loads the model while a question is being typed.
    func prewarm(for instructions: String) {
        guard warmChat?.instructions != instructions, chat == nil else { return }
        let chat = AIChat(instructions: instructions)
        chat.prewarm()
        warmChat = chat
    }

    private func send(_ title: String, prompt: @escaping @MainActor () async -> String?) {
        aiTask?.cancel()
        exchangeCounter += 1
        let id = exchangeCounter
        exchanges.append(AIExchange(id: id, question: title))
        answering = true
        query = ""
        focus()
        aiTask = Task { [weak self] in
            guard let self else { return }
            guard let text = await prompt() else {
                self.complete(id, error: "There's no text in it for Apple Intelligence to read.")
                return
            }
            do {
                let answer = try await self.reply(to: text, id: id)
                self.complete(id, answer: answer)
            } catch is CancellationError {
                self.complete(id, error: nil)
            } catch {
                self.complete(id, error: error.localizedDescription)
            }
        }
    }

    private func reply(to text: String, id: Int) async throws -> String {
        guard let chat else { throw CancellationError() }
        do {
            return try await chat.send(text) { [weak self] partial in self?.setAnswer(id, partial) }
        } catch AIFailure.tooLong where exchanges.count > 1 {
            // The chat is full: carry on in a fresh one with just this question.
            let fresh = AIChat(instructions: chat.instructions)
            self.chat = fresh
            return try await fresh.send(text) { [weak self] partial in self?.setAnswer(id, partial) }
        }
    }

    private func setAnswer(_ id: Int, _ text: String) {
        guard let index = exchanges.firstIndex(where: { $0.id == id }) else { return }
        exchanges[index].answer = text
    }

    private func complete(_ id: Int, answer: String? = nil, error: String? = nil) {
        guard let index = exchanges.firstIndex(where: { $0.id == id }) else { return }
        if let answer { exchanges[index].answer = answer }
        exchanges[index].error = error
        exchanges[index].done = true
        answering = false
    }

    /// Without **bold** marks and stray quotes, for pasting.
    static func plain(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if out.count > 1, out.hasPrefix("\""), out.hasSuffix("\""), !out.dropFirst().dropLast().contains("\"") {
            out = String(out.dropFirst().dropLast())
        }
        return out
    }

    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Snapshots

    func setPreviewSelection(_ selected: SelectedText?) {
        resetAnswers()
        selectedText = selected
        query = ""
        update()
    }

    func setPreviewAnswer(_ pairs: [(question: String, answer: String)], replace target: SelectedText? = nil, replaces: Bool = false) {
        resetAnswers()
        query = ""
        replaceTarget = target
        answerReplaces = replaces
        exchanges = pairs.enumerated().map { index, pair in
            AIExchange(id: index + 1, question: pair.question, answer: pair.answer, done: true)
        }
        update()
    }
}
