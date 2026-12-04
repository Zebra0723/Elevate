import AppKit
import ImageIO
import Vision

/// Reads the words in an image (a screenshot), on this Mac with Apple's
/// Vision framework. Nothing leaves the Mac.
enum ScreenText {
    nonisolated static func read(_ url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return read(image)
    }

    nonisolated static func read(_ image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

/// The text selected in the app in front, read (and written back) through
/// Accessibility, which fn Space already has.
struct SelectedText {
    let text: String
    let appName: String?
    let canReplace: Bool
    private let element: AXUIElement

    /// What's selected right now, or nil (nothing selected, a password
    /// field, an app that doesn't share its selection, or no permission).
    static func current() -> SelectedText? {
        guard AXIsProcessTrusted() else { return nil }
        let system = AXUIElementCreateSystemWide()
        // Never wait long on an app that's busy.
        AXUIElementSetMessagingTimeout(system, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.3)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var settable: DarwinBoolean = false
        let canReplace = AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success
            && settable.boolValue
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName
        return SelectedText(text: text, appName: appName, canReplace: canReplace, element: element)
    }

    /// Puts `newText` in place of the selection. False if the app said no.
    func replace(with newText: String) -> Bool {
        AXUIElementSetMessagingTimeout(element, 1)
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, newText as CFString) == .success
    }

    /// For snapshots.
    static func preview(_ text: String, app: String) -> SelectedText {
        SelectedText(text: text, appName: app, canReplace: true, element: AXUIElementCreateSystemWide())
    }
}
