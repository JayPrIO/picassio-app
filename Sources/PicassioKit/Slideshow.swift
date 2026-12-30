import Foundation

/// Decides when a slideshow moves on. Always ready, never playing until asked.
///
/// The countdown starts when a photo is on screen, so a slow RAW file still
/// gets its full time.
@MainActor
public final class Slideshow {
    public typealias Cancel = () -> Void
    public typealias Scheduler = (TimeInterval, @escaping @MainActor () -> Void) -> Cancel

    public static let intervals: [TimeInterval] = [1, 2, 3, 5, 8, 10, 15, 30]

    public private(set) var isPlaying = false
    public var interval: TimeInterval { didSet { if pending != nil { startCountdown() } } }
    /// Show the next photo. The slideshow waits for `photoShown` or `photoFailed`.
    public var onAdvance: () -> Void = {}
    public var onStateChange: (Bool) -> Void = { _ in }

    private let schedule: Scheduler
    private var pending: Cancel?
    private var failuresInARow = 0
    /// False while a photo loads. There is nothing to time yet.
    private var photoIsUp = true

    public init(interval: TimeInterval = 3, schedule: @escaping Scheduler = Slideshow.timer) {
        self.interval = interval
        self.schedule = schedule
    }

    public func play() {
        guard !isPlaying else { return }
        isPlaying = true
        failuresInARow = 0
        onStateChange(true)
        if photoIsUp { startCountdown() }
    }

    public func pause() {
        guard isPlaying else { return }
        isPlaying = false
        stopCountdown()
        onStateChange(false)
    }

    /// A different photo is loading, whoever asked for it.
    public func photoChanging() {
        photoIsUp = false
        stopCountdown()
    }

    public func photoShown() {
        photoIsUp = true
        failuresInARow = 0
        if isPlaying { startCountdown() }
    }

    /// Skips an unreadable photo, and gives up once a whole lap has failed.
    public func photoFailed(outOf count: Int) {
        photoIsUp = true
        guard isPlaying else { return }
        failuresInARow += 1
        if failuresInARow >= count { pause() } else { onAdvance() }
    }

    private func startCountdown() {
        stopCountdown()
        pending = schedule(interval) { [weak self] in
            guard let self, self.isPlaying else { return }
            self.pending = nil
            self.onAdvance()
        }
    }

    private func stopCountdown() {
        pending?()
        pending = nil
    }

    public static let timer: Scheduler = { delay, action in
        let task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { action() }
        }
        return { task.cancel() }
    }
}
