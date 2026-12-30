import CoreGraphics

/// Tone and color sliders. Every value is 0 when untouched.
public struct Adjustments: Equatable, Sendable {
    /// Stops of light, -2...2.
    public var exposure = 0.0
    /// The rest run -1...1, except sharpness, which runs 0...1.
    public var brightness = 0.0
    public var contrast = 0.0
    public var highlights = 0.0
    public var shadows = 0.0
    public var saturation = 0.0
    public var temperature = 0.0
    public var tint = 0.0
    public var sharpness = 0.0

    public init() {}
}

/// Everything the user has done to a photo, as a value. Pixels stay untouched
/// until the recipe is rendered by `EditPipeline`.
public struct EditRecipe: Equatable, Sendable {
    /// Degrees clockwise, -45...45. Applied first.
    public var straighten = 0.0
    /// Unit rectangle (origin top-left, y down) within the straightened photo,
    /// before `orientation`. That is why rotating after a crop keeps the crop.
    public var crop: CGRect?
    /// Rotations and flips. Applied after the crop.
    public var orientation = PhotoOrientation.identity
    public var adjustments = Adjustments()

    public init() {}

    public var isIdentity: Bool { self == EditRecipe() }

    /// True when only rotation or flipping changed, which some formats can
    /// store without re-encoding the picture.
    public var isOrientationOnly: Bool {
        var other = self
        other.orientation = .identity
        return other.isIdentity && orientation != .identity
    }

    /// The crop as the user sees it, with rotation and flips applied.
    public var displayedCrop: CGRect? {
        get { crop.map(orientation.apply(to:)) }
        set {
            let full = CGRect(x: 0, y: 0, width: 1, height: 1)
            guard let clipped = newValue?.intersection(full), !clipped.isEmpty else {
                crop = nil
                return
            }
            let isWhole = clipped.minX < 0.0005 && clipped.minY < 0.0005
                && clipped.maxX > 0.9995 && clipped.maxY > 0.9995
            crop = isWhole ? nil : orientation.inverse.apply(to: clipped)
        }
    }
}

/// The edits to one photo, with undo and redo.
public struct EditHistory: Equatable, Sendable {
    public private(set) var current = EditRecipe()
    private var saved = EditRecipe()
    private var undoStack: [EditRecipe] = []
    private var redoStack: [EditRecipe] = []
    private var openGroup: String?

    public init() {}

    public var hasEdits: Bool { !current.isIdentity }
    /// Edits that would be lost if the photo were closed now.
    public var needsSaving: Bool { hasEdits && current != saved }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Records a change. Consecutive changes with the same `group`, such as the
    /// steps of one slider drag, undo together until `endGroup()`.
    public mutating func apply(_ recipe: EditRecipe, group: String? = nil) {
        guard recipe != current else { return }
        if group == nil || group != openGroup {
            undoStack.append(current)
        }
        openGroup = group
        redoStack.removeAll()
        current = recipe
    }

    public mutating func endGroup() { openGroup = nil }

    public mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(current)
        current = previous
        openGroup = nil
    }

    public mutating func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        current = next
        openGroup = nil
    }

    /// Call after the edits were written to another file.
    public mutating func markSaved() { saved = current }
}
