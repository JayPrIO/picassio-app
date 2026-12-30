import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum PhotoError: LocalizedError, Equatable {
    case unreadable(String)
    case tooLarge(String)
    case notWritable(String)
    case encodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): "“\(name)” can’t be opened as a photo."
        case .tooLarge(let name): "“\(name)” has too many pixels to open safely."
        case .notWritable(let name): "“\(name)” is locked or read-only."
        case .encodingFailed(let format): "The photo couldn’t be written as \(format)."
        }
    }
}

/// A photo scaled for the screen.
public struct PhotoPreview: Sendable {
    /// Upright pixels, no larger than requested.
    public let image: CGImage
    /// Upright size of the full photo, in pixels.
    public let fullSize: CGSize

    public var scale: CGFloat { CGFloat(image.width) / max(1, fullSize.width) }
}

/// Blocking reads of one photo on disk. Call off the main thread.
struct PhotoFile {
    let url: URL
    let source: CGImageSource
    let type: UTType
    let properties: [CFString: Any]

    /// A file of a few kilobytes can claim to be enormous and use up all memory
    /// when decoded. The largest cameras stay below half of this.
    static let maxPixels: CGFloat = 1_000_000_000
    private static let readable = Set(CGImageSourceCopyTypeIdentifiers() as? [String] ?? [])

    init(_ url: URL, maxPixels: CGFloat = Self.maxPixels) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source) as String?
        else { throw PhotoError.unreadable(url.lastPathComponent) }
        let type = UTType(identifier) ?? .image
        // ImageIO goes by content, so a PDF named .jpg would reach the PDF
        // engine, which is far more exposed than the photo decoders.
        guard type.conforms(to: .image) || Self.readable.contains(identifier) else {
            throw PhotoError.unreadable(url.lastPathComponent)
        }
        self.url = url
        self.source = source
        self.type = type
        properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        if let size = fullSize, size.width * size.height > maxPixels { throw PhotoError.tooLarge(url.lastPathComponent) }
    }

    /// Some RAW files are read as plain TIFF, so the extension counts too.
    var isRaw: Bool { type.conforms(to: .rawImage) || Self.hasRawExtension(url) }

    static func hasRawExtension(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .rawImage) ?? false
    }

    var orientation: CGImagePropertyOrientation {
        (properties[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init) ?? .up
    }

    var bitDepth: Int { properties[kCGImagePropertyDepth] as? Int ?? 8 }

    var hasAlpha: Bool { properties[kCGImagePropertyHasAlpha] as? Bool ?? false }

    /// Upright size in pixels.
    var fullSize: CGSize? {
        guard let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double
        else { return nil }
        return PhotoOrientation(exif: orientation).swapsAxes
            ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// A small upright version. Uses the file's embedded one when it has one.
    func thumbnail(maxPixel: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }

    /// The camera's own preview inside a RAW file: instant, but not final.
    func embeddedPreview(maxPixel: Int) -> PhotoPreview? {
        guard isRaw, let image = thumbnail(maxPixel: maxPixel) else { return nil }
        return PhotoPreview(image: image, fullSize: rawImage()?.extent.size ?? CGSize(width: image.width, height: image.height))
    }

    func preview(maxPixel: Int) throws -> PhotoPreview {
        if isRaw, let full = rawImage() {
            let size = full.extent.size
            let factor = min(1, CGFloat(maxPixel) / max(size.width, size.height))
            if let scaled = rawImage(scale: factor),
               let image = PhotoRenderer.shared.render(scaled, colorSpace: PhotoRenderer.displayP3) {
                return PhotoPreview(image: image, fullSize: size)
            }
        }
        let image = try storedImage(maxPixel: maxPixel)
        if isRaw, let whole = try? storedImage(maxPixel: Self.unlimited) {
            // Report the size of the picture that saving will use.
            return PhotoPreview(image: image, fullSize: CGSize(width: whole.width, height: whole.height))
        }
        return PhotoPreview(image: image, fullSize: fullSize ?? CGSize(width: image.width, height: image.height))
    }

    private static let unlimited = 100_000

    /// The picture as ImageIO reads it, without developing a RAW file.
    private func storedImage(maxPixel: Int) throws -> CGImage {
        let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
        // For a RAW file macOS can't develop, only its embedded preview is left.
        guard let image = decoded ?? (isRaw ? thumbnail(maxPixel: maxPixel) : nil) else {
            throw PhotoError.unreadable(url.lastPathComponent)
        }
        return image
    }

    /// Every pixel, upright.
    func fullImage() throws -> CIImage {
        if isRaw, let image = rawImage(), PhotoRenderer.shared.canRender(image) { return image }
        if let image = try? fullCGImage() { return CIImage(cgImage: image).oriented(orientation) }
        // A RAW file from a camera macOS can't develop: use the largest picture
        // stored inside it, which is also what the viewer shows.
        guard isRaw else { throw PhotoError.unreadable(url.lastPathComponent) }
        return CIImage(cgImage: try storedImage(maxPixel: Self.unlimited))
    }

    func fullCGImage() throws -> CGImage {
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, [
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary) else { throw PhotoError.unreadable(url.lastPathComponent) }
        return image
    }

    private func rawImage(scale: CGFloat = 1) -> CIImage? {
        guard let filter = CIRAWFilter(imageURL: url),
              filter.nativeSize.width * filter.nativeSize.height <= Self.maxPixels else { return nil }
        filter.scaleFactor = Float(scale)
        guard let image = filter.outputImage, !image.extent.isEmpty, !image.extent.isInfinite else { return nil }
        return image
    }
}
