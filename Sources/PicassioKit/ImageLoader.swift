import CoreImage
import Foundation
import Synchronization

/// Decodes photos in the background and remembers recent ones.
public final class ImageLoader: Sendable {
    private let thumbnails = ImageCache<CGImage>(megabytes: 150)
    private let previews = ImageCache<PhotoPreview>(megabytes: 700)
    private let thumbnailQueue = DecodeQueue(name: "thumbnails", width: 4)
    private let previewQueue = DecodeQueue(name: "previews", width: 3)

    public init() {}

    public func thumbnail(_ url: URL, maxPixel: Int = 200) async -> CGImage? {
        let key = Self.key(url, maxPixel)
        if let hit = thumbnails[key] { return hit }
        let image = try? await thumbnailQueue.run { try PhotoFile(url).thumbnail(maxPixel: maxPixel) }
        guard let image = image ?? nil else { return nil }
        thumbnails.set(image, for: key, bytes: image.bytesPerRow * image.height)
        return image
    }

    public func cachedPreview(_ url: URL, maxPixel: Int) -> PhotoPreview? {
        previews[Self.key(url, maxPixel)]
    }

    public func preview(_ url: URL, maxPixel: Int) async throws -> PhotoPreview {
        let key = Self.key(url, maxPixel)
        if let hit = previews[key] { return hit }
        let preview = try await previewQueue.run { try PhotoFile(url).preview(maxPixel: maxPixel) }
        previews.set(preview, for: key, bytes: preview.image.bytesPerRow * preview.image.height)
        return preview
    }

    /// For RAW files, the camera's embedded preview. Nil for everything else.
    public func embeddedPreview(_ url: URL, maxPixel: Int) async -> PhotoPreview? {
        guard PhotoFile.hasRawExtension(url) else { return nil }
        let preview = try? await previewQueue.run { try PhotoFile(url).embeddedPreview(maxPixel: maxPixel) }
        return preview ?? nil
    }

    public func fullImage(_ url: URL) async throws -> CIImage {
        try await previewQueue.run { try PhotoFile(url).fullImage() }
    }

    /// The modification date is part of the key, so a saved photo reloads.
    private static func key(_ url: URL, _ maxPixel: Int) -> String {
        let modified = FileFingerprint(url)?.modified.timeIntervalSinceReferenceDate ?? 0
        return "\(maxPixel)|\(modified)|\(url.path)"
    }
}

/// `NSCache` is documented as thread-safe; this states it to the compiler.
private final class ImageCache<Value: Sendable>: @unchecked Sendable {
    private final class Box { let value: Value; init(_ value: Value) { self.value = value } }
    private let cache = NSCache<NSString, Box>()

    init(megabytes: Int) { cache.totalCostLimit = megabytes * 1_048_576 }

    subscript(key: String) -> Value? { cache.object(forKey: key as NSString)?.value }

    func set(_ value: Value, for key: String, bytes: Int) {
        cache.setObject(Box(value), forKey: key as NSString, cost: bytes)
    }
}

/// Runs blocking decodes off the main thread, a few at a time, and skips work
/// whose task was cancelled while it waited.
public final class DecodeQueue: Sendable {
    private let queue: OperationQueue

    public init(name: String, width: Int) {
        queue = OperationQueue()
        queue.name = name
        queue.maxConcurrentOperationCount = width
        queue.qualityOfService = .userInitiated
    }

    public func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let cancelled = CancelFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.addOperation {
                    if cancelled.isSet {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        continuation.resume(with: Result { try autoreleasepool { try work() } })
                    }
                }
            }
        } onCancel: {
            cancelled.set()
        }
    }
}

public final class CancelFlag: Sendable {
    private let state = Mutex(false)
    public init() {}
    public var isSet: Bool { state.withLock { $0 } }
    public func set() { state.withLock { $0 = true } }
}
