import AppKit

/// Checks for Apple Intelligence that need no person: whether the model is
/// there, reading text from an image, what each kind of question would
/// send, and (when the model runs here) one tiny question.
@MainActor
enum AIReport {
    /// `Elevate --ai-report`: status, reading text, and a live question.
    static func live() async -> String {
        var out = "status: \(AppleIntelligence.status) (\(AppleIntelligence.statusText))\n"
        out += ocrCheck() + "\n"
        guard AppleIntelligence.isAvailable else {
            return out + "question: skipped, the model isn't available here\n"
        }
        let chat = AIChat(instructions: AIPrompts.writer)
        let start = Date()
        do {
            let answer = try await chat.send("Reply with only the word: ready") { _ in }
            let seconds = String(format: "%.1f", Date().timeIntervalSince(start))
            out += "question: answered in \(seconds)s: \(answer)\n"
        } catch {
            out += "question: failed: \(error.localizedDescription)\n"
        }
        return out
    }

    /// Draws a line of text and reads it back.
    static func ocrCheck() -> String {
        guard let image = testImage("Elevate OCR test 42") else { return "ocr: couldn't draw the test image" }
        let read = ScreenText.read(image) ?? ""
        let ok = read.contains("OCR test 42")
        return "ocr: \(ok ? "ok" : "FAILED") (read \"\(read.replacingOccurrences(of: "\n", with: " / "))\")"
    }

    static func testImage(_ text: String) -> CGImage? {
        let width = 900
        let height = 200
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 56, weight: .medium),
            .foregroundColor: NSColor.black,
        ]
        (text as NSString).draw(at: NSPoint(x: 40, y: 70), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    /// What each kind of question sends, built from the snapshot's sample
    /// data, with a rough size check against the model's ~4,000-token limit.
    static func prompts(notch: NotchViewModel, now: Date = Date()) -> String {
        var out = ""
        func add(_ title: String, _ prompt: String) {
            let tokens = prompt.count / 4
            out += "=== \(title) (~\(tokens) tokens\(tokens > 2_500 ? ", TOO BIG" : "")) ===\n\(prompt)\n\n"
        }

        let questions = [
            "what's due this week?",
            "how much have I made this month?",
            "what's Maya's order?",
            "what song is this?",
            "how is my tennis bot doing?",
            "write a haiku about autumn",
        ]
        for question in questions {
            add("question: \(question)", AIPrompts.question(question, notch: notch, now: now))
        }
        add("follow-up without facts: make it shorter", AIPrompts.followUp("make it shorter", notch: notch, now: now))

        if let summary = notch.orders.summary { add("Summarise My Orders", AIPrompts.ordersRequest(summary, now: now)) }
        if let tennis = notch.tennis.summary { add("Explain My Tennis Picks", AIPrompts.tennisRequest(tennis, now: now)) }
        add("What's This Song About?", AIPrompts.songRequest(SampleMusic.track(), lyrics: SampleMusic.lyrics()))
        let screenText = testImage("Error: disk full (code 28)").flatMap { ScreenText.read($0) } ?? "(nothing read)"
        add("Explain Latest Screenshot", AIPrompts.screenshotRequest(screenText))
        add("Fix Spelling & Grammar", AIPrompts.textRequest(AIPrompts.TextAction.fix.instruction, text: "teh meeting is tmrw at 3, dont be late"))
        add("text too long", AIPrompts.textRequest(AIPrompts.TextAction.summarise.instruction, text: String(repeating: "word ", count: 3_000)))

        out += "=== looks like a question ===\n"
        for text in ["saf", "system settings", "what's due", "write a birthday message", "is it raining", "spotify", "translate hola", "my orders this week please"] {
            out += "\(text): \(CommandModel.looksLikeQuestion(text))\n"
        }
        out += "\n=== plain (for pasting) ===\n"
        for text in ["**Hi** there", "\"Quoted reply\"", "She said \"hi\" and left"] {
            out += "\(text) -> \(CommandModel.plain(text))\n"
        }
        return out
    }
}
