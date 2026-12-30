import CoreGraphics
import ImageIO

/// One of the 8 ways a photo can be turned or mirrored.
///
/// Stored as "mirror left-to-right first, then turn clockwise", which makes any
/// sequence of rotations and flips collapse into a single value.
public struct PhotoOrientation: Equatable, Hashable, Sendable {
    public private(set) var mirrored: Bool
    /// Clockwise quarter turns, 0...3, applied after mirroring.
    public private(set) var quarterTurns: Int

    public static let identity = PhotoOrientation(mirrored: false, quarterTurns: 0)

    public static let all: [PhotoOrientation] = [false, true].flatMap { mirrored in
        (0..<4).map { PhotoOrientation(mirrored: mirrored, quarterTurns: $0) }
    }

    public init(mirrored: Bool, quarterTurns: Int) {
        self.mirrored = mirrored
        self.quarterTurns = ((quarterTurns % 4) + 4) % 4
    }

    public init(exif: CGImagePropertyOrientation) {
        switch exif {
        case .up: self.init(mirrored: false, quarterTurns: 0)
        case .right: self.init(mirrored: false, quarterTurns: 1)
        case .down: self.init(mirrored: false, quarterTurns: 2)
        case .left: self.init(mirrored: false, quarterTurns: 3)
        case .upMirrored: self.init(mirrored: true, quarterTurns: 0)
        case .rightMirrored: self.init(mirrored: true, quarterTurns: 1)
        case .downMirrored: self.init(mirrored: true, quarterTurns: 2)
        case .leftMirrored: self.init(mirrored: true, quarterTurns: 3)
        }
    }

    public var exif: CGImagePropertyOrientation {
        switch (mirrored, quarterTurns) {
        case (false, 1): .right
        case (false, 2): .down
        case (false, 3): .left
        case (true, 0): .upMirrored
        case (true, 1): .rightMirrored
        case (true, 2): .downMirrored
        case (true, 3): .leftMirrored
        default: .up
        }
    }

    /// True when width and height trade places.
    public var swapsAxes: Bool { quarterTurns % 2 == 1 }

    /// The result of applying `first`, then `self`.
    public func after(_ first: PhotoOrientation) -> PhotoOrientation {
        PhotoOrientation(
            mirrored: mirrored != first.mirrored,
            quarterTurns: quarterTurns + (mirrored ? -first.quarterTurns : first.quarterTurns)
        )
    }

    public var inverse: PhotoOrientation {
        mirrored ? self : PhotoOrientation(mirrored: false, quarterTurns: -quarterTurns)
    }

    public mutating func rotateClockwise() {
        self = PhotoOrientation(mirrored: false, quarterTurns: 1).after(self)
    }

    public mutating func rotateCounterclockwise() {
        self = PhotoOrientation(mirrored: false, quarterTurns: 3).after(self)
    }

    public mutating func flipHorizontal() {
        self = PhotoOrientation(mirrored: true, quarterTurns: 0).after(self)
    }

    public mutating func flipVertical() {
        self = PhotoOrientation(mirrored: true, quarterTurns: 2).after(self)
    }

    /// Maps a point in the unit square (origin top-left, y down).
    public func apply(to point: CGPoint) -> CGPoint {
        var p = mirrored ? CGPoint(x: 1 - point.x, y: point.y) : point
        for _ in 0..<quarterTurns { p = CGPoint(x: 1 - p.y, y: p.x) }
        return p
    }

    /// Maps a rectangle in the unit square (origin top-left, y down).
    public func apply(to rect: CGRect) -> CGRect {
        let a = apply(to: CGPoint(x: rect.minX, y: rect.minY))
        let b = apply(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
