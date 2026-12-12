import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision

/// A photo after cutting out, as PNG.
struct HeadphonesCutOut: Sendable {
    let png: Data
    /// False when no headphones were found, so the whole photo is used.
    let removedBackground: Bool
    let width: Int
    let height: Int
}

/// Your own picture of your headphones for the connect card, with its
/// background cut away on this Mac (Vision). Kept in Application Support.
@MainActor
final class HeadphonesPhoto: ObservableObject {
    static let shared = HeadphonesPhoto()

    /// The cut-out picture, or nil to use the drawing.
    @Published private(set) var image: NSImage?
    @Published private(set) var isWorking = false
    /// What happened with the last photo picked.
    @Published private(set) var message: String?

    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Elevate", isDirectory: true).appendingPathComponent("Headphones.png")
    }

    private init() {
        image = NSImage(contentsOf: Self.fileURL)
    }

    /// Asks for a photo, then cuts it out and uses it.
    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Pick a photo of your headphones. Elevate cuts out the background."
        panel.prompt = "Use Photo"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(url)
    }

    func use(_ url: URL) {
        isWorking = true
        message = nil
        Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                HeadphonesPhoto.cutOut(url)
            }.value
            self?.finish(result)
        }
    }

    private func finish(_ result: HeadphonesCutOut?) {
        isWorking = false
        guard let result, let picture = NSImage(data: result.png) else {
            message = "Couldn't open that picture. Try a JPEG, PNG or HEIC."
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: Self.fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try result.png.write(to: Self.fileURL, options: .atomic)
        } catch {
            message = "Couldn't save it: \(error.localizedDescription)"
            return
        }
        image = picture
        AppSettings.shared.headphonesUsePhoto = true
        message = result.removedBackground
            ? "Background removed."
            : "Couldn't find the headphones in it, so the whole photo is used."
    }

    /// Goes back to the drawing and forgets the photo.
    func remove() {
        try? FileManager.default.removeItem(at: Self.fileURL)
        image = nil
        message = nil
        AppSettings.shared.headphonesUsePhoto = false
    }

    /// For snapshots: a picture that isn't saved.
    func setPreview(_ picture: NSImage?) {
        image = picture
    }

    // MARK: - Cutting out

    /// Reads the photo the right way up, at most 1400 pixels across, and
    /// lifts the headphones off their background. Already-transparent
    /// pictures are just trimmed.
    nonisolated static func cutOut(_ url: URL) -> HeadphonesCutOut? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1400,
        ]
        guard let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        if hasTransparency(photo) {
            return encode(trimmed(photo) ?? photo, removedBackground: true)
        }
        if let lifted = foreground(photo) {
            return encode(trimmed(lifted) ?? lifted, removedBackground: true)
        }
        return encode(photo, removedBackground: false)
    }

    /// Vision's "lift subject from background", the same as in Photos.
    nonisolated static func foreground(_ photo: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: photo, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
            let buffer = try observation.generateMaskedImage(
                ofInstances: observation.allInstances,
                from: handler,
                croppedToInstancesExtent: true
            )
            let lifted = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(lifted, from: lifted.extent)
        } catch {
            return nil
        }
    }

    /// The picture's pixels as RGBA, premultiplied.
    nonisolated private static func pixels(_ image: CGImage) -> (data: [UInt8], width: Int, height: Int)? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = data.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? (data, width, height) : nil
    }

    /// True if a fair part of the picture is see-through (a PNG that's
    /// already cut out).
    nonisolated static func hasTransparency(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        default:
            break
        }
        guard let bitmap = pixels(image) else { return false }
        let data = bitmap.data
        var clear = 0
        var index = 3
        while index < data.count {
            if data[index] < 200 { clear += 1 }
            index += 4 * 7
        }
        let sampled = max(1, bitmap.width * bitmap.height / 7)
        return clear * 20 > sampled
    }

    /// Crops away see-through edges, leaving a small margin.
    nonisolated static func trimmed(_ image: CGImage) -> CGImage? {
        guard let bitmap = pixels(image) else { return nil }
        let data = bitmap.data
        let width = bitmap.width
        let height = bitmap.height
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            let row = y * width * 4
            for x in 0..<width where data[row + x * 4 + 3] > 12 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let margin = max(4, (maxX - minX) / 40)
        // The bitmap's rows run top to bottom, the same as cropping(to:).
        let rect = CGRect(
            x: max(0, minX - margin),
            y: max(0, minY - margin),
            width: min(width, maxX + margin + 1) - max(0, minX - margin),
            height: min(height, maxY + margin + 1) - max(0, minY - margin)
        )
        return image.cropping(to: rect)
    }

    nonisolated private static func encode(_ image: CGImage, removedBackground: Bool) -> HeadphonesCutOut? {
        guard let png = pngData(image) else { return nil }
        return HeadphonesCutOut(png: png, removedBackground: removedBackground, width: image.width, height: image.height)
    }

    nonisolated static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
