import AppKit
import PicassioKit

/// The crop rectangle drawn over the photo, with handles to drag.
final class CropOverlay: NSView {
    /// Unit rectangle within the photo, y down.
    var rect = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { needsDisplay = true } }
    /// Where the photo is, in this view's coordinates (y up).
    var photoFrame = CGRect.zero { didSet { needsDisplay = true; window?.invalidateCursorRects(for: self) } }
    var shape: CGFloat?
    var onChange: (CGRect) -> Void = { _ in }

    private enum Drag { case move(from: CGPoint, original: CGRect), handle(CropGeometry.Handle, original: CGRect) }
    private var drag: Drag?

    private func toView(_ r: CGRect) -> CGRect {
        CGRect(x: photoFrame.minX + r.minX * photoFrame.width, y: photoFrame.maxY - r.maxY * photoFrame.height,
               width: r.width * photoFrame.width, height: r.height * photoFrame.height)
    }

    private func toUnit(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - photoFrame.minX) / max(1, photoFrame.width), y: (photoFrame.maxY - p.y) / max(1, photoFrame.height))
    }

    private func viewPosition(_ handle: CropGeometry.Handle) -> CGPoint {
        let r = toView(rect)
        return CGPoint(x: r.midX + CGFloat(handle.x) * r.width / 2, y: r.midY - CGFloat(handle.y) * r.height / 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard photoFrame.width > 0 else { return }
        let r = toView(rect)
        let outside = NSBezierPath(rect: photoFrame)
        outside.append(NSBezierPath(rect: r).reversed)
        NSColor.black.withAlphaComponent(0.6).setFill()
        outside.fill()

        NSColor.white.withAlphaComponent(0.45).setStroke()
        for i in 1...2 {
            let (x, y) = (r.minX + r.width * CGFloat(i) / 3, r.minY + r.height * CGFloat(i) / 3)
            NSBezierPath.strokeLine(from: CGPoint(x: x, y: r.minY), to: CGPoint(x: x, y: r.maxY))
            NSBezierPath.strokeLine(from: CGPoint(x: r.minX, y: y), to: CGPoint(x: r.maxX, y: y))
        }
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: r)
        border.lineWidth = 1.5
        border.stroke()

        NSColor.white.setFill()
        for handle in CropGeometry.Handle.all {
            let p = viewPosition(handle)
            NSBezierPath(ovalIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)).fill()
        }
    }

    override func resetCursorRects() {
        let r = toView(rect)
        if r.width > 0 { addCursorRect(r, cursor: .openHand) }
        for handle in CropGeometry.Handle.all {
            let p = viewPosition(handle)
            addCursorRect(CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22), cursor: cursor(for: handle))
        }
    }

    private func cursor(for handle: CropGeometry.Handle) -> NSCursor {
        let position: NSCursor.FrameResizePosition = switch (handle.x, handle.y) {
        case (-1, -1): .topLeft
        case (0, -1): .top
        case (1, -1): .topRight
        case (-1, 0): .left
        case (1, 0): .right
        case (-1, 1): .bottomLeft
        case (0, 1): .bottom
        default: .bottomRight
        }
        return .frameResize(position: position, directions: .all)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let nearest = CropGeometry.Handle.all
            .map { (handle: $0, distance: hypot(viewPosition($0).x - p.x, viewPosition($0).y - p.y)) }
            .min { $0.distance < $1.distance }
        if let nearest, nearest.distance < 16 {
            drag = .handle(nearest.handle, original: rect)
        } else if toView(rect).contains(p) {
            drag = .move(from: toUnit(p), original: rect)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = toUnit(convert(event.locationInWindow, from: nil))
        switch drag {
        case .move(let start, let original):
            rect = CropGeometry.move(original, by: CGPoint(x: p.x - start.x, y: p.y - start.y))
        case .handle(let handle, let original):
            rect = CropGeometry.resize(original, handle: handle, to: p, shape: shape)
        case nil: return
        }
        onChange(rect)
    }

    override func mouseUp(with event: NSEvent) {
        drag = nil
        window?.invalidateCursorRects(for: self)
    }
}
