import AppKit
import PicassioKit

/// Shows one photo, with zoom and pan. Knows nothing about files or edits.
final class PhotoCanvas: NSView {
    struct ZoomState: Equatable {
        var percent = 100
        /// 0 is "fit", 1 is the closest zoom.
        var position = 0.0
    }

    var onBackgroundClick: () -> Void = {}
    var onZoomChange: (ZoomState) -> Void = { _ in }
    /// The visible part (unit rectangle, y down) needs more pixels than the
    /// preview has, at this many output pixels per photo pixel.
    var onDetailNeeded: (CGRect, CGFloat) -> Void = { _, _ in }
    /// The photo moved or changed size on screen.
    var onLayoutChange: () -> Void = {}

    /// Space kept free around the photo for the controls.
    var insets = NSEdgeInsets() {
        didSet { if !NSEdgeInsetsEqual(insets, oldValue) { relayout(animated: true) } }
    }

    private(set) var imageSize = CGSize.zero
    private(set) var imageFrame = CGRect.zero
    private var shownImage: CGImage?
    private var imageLayer = PhotoCanvas.makeImageLayer()
    private let detailLayer = CALayer()
    private var detailArea: CGRect?
    private var detailTask: Task<Void, Never>?
    /// Points per photo pixel. Nil means "fit".
    private var zoom: CGFloat?
    /// Photo center relative to the viewport center, in points.
    private var offset = CGPoint.zero
    private var dragStart: (mouse: CGPoint, offset: CGPoint)?
    private var dragged = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(imageLayer)
        detailLayer.contentsGravity = .resize
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("PhotoCanvas isn’t made from a nib") }

    private static func makeImageLayer() -> CALayer {
        let layer = CALayer()
        layer.contentsGravity = .resize
        layer.minificationFilter = .trilinear
        layer.shadowColor = .black
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 18
        layer.shadowOffset = .zero
        return layer
    }

    // MARK: Showing photos

    /// - Parameters:
    ///   - size: the photo's true size in pixels, which may exceed `image`.
    ///   - keepZoom: stay where the user is, as when only colors changed.
    func display(_ image: CGImage, size: CGSize, keepZoom: Bool, fade: Bool) {
        clearDetail()
        if !keepZoom || size != imageSize {
            zoom = nil
            offset = .zero
        }
        imageSize = size
        shownImage = image

        if fade, imageLayer.contents != nil {
            let old = imageLayer
            imageLayer = Self.makeImageLayer()
            imageLayer.contents = image
            layer?.addSublayer(imageLayer)
            relayout()
            crossfade(from: old, to: imageLayer)
        } else {
            withoutAnimation { imageLayer.contents = image }
            relayout()
        }
    }

    func clear() {
        clearDetail()
        withoutAnimation { imageLayer.contents = nil; imageLayer.shadowOpacity = 0 }
        shownImage = nil
        imageSize = .zero
        imageFrame = .zero
    }

    func showDetail(_ image: CGImage, area: CGRect) {
        withoutAnimation {
            detailArea = area
            detailLayer.contents = image
            if detailLayer.superlayer !== imageLayer { imageLayer.addSublayer(detailLayer) }
            layoutDetail()
        }
    }

    private func clearDetail() {
        detailTask?.cancel()
        detailArea = nil
        withoutAnimation { detailLayer.removeFromSuperlayer(); detailLayer.contents = nil }
    }

    private func crossfade(from old: CALayer, to new: CALayer) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { old.removeFromSuperlayer() } }
        for (layer, from, to) in [(old, 1.0, 0.0), (new, 0.0, 1.0)] {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = from
            animation.toValue = to
            animation.duration = 0.5
            layer.opacity = Float(to)
            layer.add(animation, forKey: "fade")
        }
        CATransaction.commit()
    }

    // MARK: Layout

    private var pixelsPerPoint: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    private var viewport: CGRect {
        CGRect(x: insets.left, y: insets.bottom,
               width: max(50, bounds.width - insets.left - insets.right),
               height: max(50, bounds.height - insets.top - insets.bottom))
    }

    /// Fills the space, but doesn't blow up small images.
    private var fitZoom: CGFloat {
        guard imageSize.width > 0, imageSize.height > 0 else { return 1 }
        return min(viewport.width / imageSize.width, viewport.height / imageSize.height, 1)
    }

    private var maxZoom: CGFloat { max(8 / pixelsPerPoint, fitZoom * 4) }
    private var currentZoom: CGFloat { zoom ?? fitZoom }
    var isZoomedIn: Bool { zoom != nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        relayout()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        relayout()
    }

    private func relayout(animated: Bool = false) {
        guard imageSize.width > 0, bounds.width > 0 else { return }
        let area = viewport
        let size = CGSize(width: imageSize.width * currentZoom, height: imageSize.height * currentZoom)
        // Pan only as far as the photo overflows.
        let slack = CGSize(width: max(0, size.width - area.width) / 2, height: max(0, size.height - area.height) / 2)
        offset.x = min(max(offset.x, -slack.width), slack.width)
        offset.y = min(max(offset.y, -slack.height), slack.height)
        imageFrame = CGRect(x: area.midX + offset.x - size.width / 2, y: area.midY + offset.y - size.height / 2,
                            width: size.width, height: size.height)

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.2)
        imageLayer.frame = imageFrame
        imageLayer.shadowOpacity = 0.5
        imageLayer.shadowPath = CGPath(rect: imageLayer.bounds, transform: nil)
        // Show real pixels once they are big enough to see.
        imageLayer.magnificationFilter = currentZoom * pixelsPerPoint >= 4 ? .nearest : .linear
        detailLayer.magnificationFilter = imageLayer.magnificationFilter
        layoutDetail()
        CATransaction.commit()

        let span = log(maxZoom / fitZoom)
        onZoomChange(ZoomState(
            percent: Int((currentZoom * pixelsPerPoint * 100).rounded()),
            position: zoom == nil || span <= 0 ? 0 : min(max(0, log(currentZoom / fitZoom) / span), 1)
        ))
        onLayoutChange()
        requestDetail()
    }

    private func layoutDetail() {
        guard let area = detailArea else { return }
        let size = imageLayer.bounds.size
        detailLayer.frame = CGRect(x: area.minX * size.width, y: (1 - area.maxY) * size.height,
                                   width: area.width * size.width, height: area.height * size.height)
    }

    private func requestDetail() {
        detailTask?.cancel()
        guard let shownImage else { return }
        let available = CGFloat(shownImage.width) / imageSize.width
        let needed = min(1, currentZoom * pixelsPerPoint)
        let visible = imageFrame.intersection(bounds)
        guard needed > available * 1.05, !visible.isEmpty else { return }
        let area = CGRect(x: (visible.minX - imageFrame.minX) / imageFrame.width,
                          y: (imageFrame.maxY - visible.maxY) / imageFrame.height,
                          width: visible.width / imageFrame.width, height: visible.height / imageFrame.height)
        detailTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            if !Task.isCancelled { self?.onDetailNeeded(area, needed) }
        }
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    // MARK: Zoom

    func zoomToFit() { zoom = nil; offset = .zero; relayout(animated: true) }
    func zoomToActualPixels() { setZoom(1 / pixelsPerPoint, around: nil, animated: true) }
    func zoom(by factor: CGFloat) { setZoom(currentZoom * factor, around: nil, animated: true) }

    func zoom(toPosition position: Double) {
        setZoom(fitZoom * pow(maxZoom / fitZoom, position), around: nil, animated: false)
    }

    private func setZoom(_ value: CGFloat, around point: CGPoint?, animated: Bool) {
        guard imageSize.width > 0 else { return }
        let old = currentZoom
        let new = min(max(value, min(fitZoom, 1 / pixelsPerPoint)), maxZoom)
        let center = CGPoint(x: viewport.midX, y: viewport.midY)
        let pivot = point ?? center
        offset.x = pivot.x + (center.x + offset.x - pivot.x) * new / old - center.x
        offset.y = pivot.y + (center.y + offset.y - pivot.y) * new / old - center.y
        zoom = abs(new - fitZoom) < 0.0001 ? nil : new
        relayout(animated: animated)
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func location(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, imageFrame.contains(location(event)) {
            if isZoomedIn { zoomToFit() } else { setZoom(max(1 / pixelsPerPoint, fitZoom * 2), around: location(event), animated: true) }
            dragStart = nil
            return
        }
        dragStart = (location(event), offset)
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let now = location(event)
        if hypot(now.x - start.mouse.x, now.y - start.mouse.y) > 3 { dragged = true }
        guard isZoomedIn, dragged else { return }
        offset = CGPoint(x: start.offset.x + now.x - start.mouse.x, y: start.offset.y + now.y - start.mouse.y)
        relayout()
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil }
        guard let start = dragStart, !dragged else { return }
        // A stray click just off the edge shouldn't close the viewer.
        if !imageFrame.insetBy(dx: -8, dy: -8).contains(start.mouse) { onBackgroundClick() }
    }

    override func scrollWheel(with event: NSEvent) {
        if event.hasPreciseScrollingDeltas {
            guard isZoomedIn else { return }
            offset.x += event.scrollingDeltaX
            offset.y -= event.scrollingDeltaY
            relayout()
        } else if event.scrollingDeltaY != 0 {
            setZoom(currentZoom * pow(1.12, event.scrollingDeltaY), around: location(event), animated: false)
        }
    }

    override func magnify(with event: NSEvent) {
        setZoom(currentZoom * (1 + event.magnification), around: location(event), animated: false)
    }
}
