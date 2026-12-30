import CoreGraphics

public enum CropRatio: String, CaseIterable, Identifiable, Sendable {
    case free = "Free", original = "Original", square = "Square"
    case fiveFour = "5 : 4", fourThree = "4 : 3", threeTwo = "3 : 2", sixteenNine = "16 : 9"

    public var id: String { rawValue }

    /// Width over height, or nil when any shape is allowed.
    public func value(photo: CGSize, swapped: Bool) -> CGFloat? {
        let ratio: CGFloat
        switch self {
        case .free: return nil
        case .original: ratio = photo.width / max(1, photo.height)
        case .square: ratio = 1
        case .fiveFour: ratio = 5 / 4
        case .fourThree: ratio = 4 / 3
        case .threeTwo: ratio = 3 / 2
        case .sixteenNine: ratio = 16 / 9
        }
        return swapped ? 1 / ratio : ratio
    }
}

/// Moves and resizes a crop rectangle inside the unit square (y down).
///
/// `shape` is width over height in unit space: the pixel ratio times
/// photo height over photo width. Nil allows any shape.
public enum CropGeometry {
    public struct Handle: Equatable, Hashable, Sendable {
        /// -1 left or top, 1 right or bottom, 0 neither.
        public let x: Int, y: Int
        public init(x: Int, y: Int) { self.x = x; self.y = y }
        public static let all = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)].map(Handle.init)

        public func position(in rect: CGRect) -> CGPoint {
            CGPoint(x: rect.midX + CGFloat(x) * rect.width / 2, y: rect.midY + CGFloat(y) * rect.height / 2)
        }
    }

    public static let smallest: CGFloat = 0.02

    public static func move(_ rect: CGRect, by delta: CGPoint) -> CGRect {
        CGRect(x: min(max(0, rect.minX + delta.x), 1 - rect.width),
               y: min(max(0, rect.minY + delta.y), 1 - rect.height),
               width: rect.width, height: rect.height)
    }

    /// Drags a handle to a point while the opposite side stays put.
    public static func resize(_ rect: CGRect, handle: Handle, to point: CGPoint, shape: CGFloat?) -> CGRect {
        let p = CGPoint(x: min(max(0, point.x), 1), y: min(max(0, point.y), 1))
        guard let shape else {
            var (left, right, top, bottom) = (rect.minX, rect.maxX, rect.minY, rect.maxY)
            if handle.x < 0 { left = min(p.x, right - smallest) }
            if handle.x > 0 { right = max(p.x, left + smallest) }
            if handle.y < 0 { top = min(p.y, bottom - smallest) }
            if handle.y > 0 { bottom = max(p.y, top + smallest) }
            return CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }

        let anchor = Handle(x: -handle.x, y: -handle.y).position(in: rect)
        let roomX = room(from: anchor.x, toward: handle.x), roomY = room(from: anchor.y, toward: handle.y)
        let wantX = handle.x == 0 ? 0 : max(0, (p.x - anchor.x) * CGFloat(handle.x))
        let wantY = handle.y == 0 ? 0 : max(0, (p.y - anchor.y) * CGFloat(handle.y))
        let width = min(max(wantX, wantY * shape, smallest, smallest * shape), roomX, roomY * shape)
        let height = width / shape
        return CGRect(x: anchor.x + CGFloat(handle.x) * width / 2 - width / 2,
                      y: anchor.y + CGFloat(handle.y) * height / 2 - height / 2,
                      width: width, height: height)
    }

    /// Room to grow from the anchor. An edge handle grows both ways across.
    private static func room(from anchor: CGFloat, toward direction: Int) -> CGFloat {
        switch direction {
        case 1...: 1 - anchor
        case ..<0: anchor
        default: 2 * min(anchor, 1 - anchor)
        }
    }

    /// The largest rectangle of a shape with the same center, no bigger than needed.
    public static func fit(_ rect: CGRect, shape: CGFloat?) -> CGRect {
        guard let shape else { return rect }
        let width = min(max(rect.width, rect.height * shape), 1, shape)
        let height = width / shape
        return CGRect(x: min(max(0, rect.midX - width / 2), 1 - width),
                      y: min(max(0, rect.midY - height / 2), 1 - height),
                      width: width, height: height)
    }
}
