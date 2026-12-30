import AppKit
import PicassioKit
import Testing
@testable import Picassio

@MainActor @Suite(.serialized) struct WindowModeTests {
    private let screen = NSScreen.main!

    /// The photo sits inside the window and clear of the controls.
    private func photoFits(_ v: Viewer) -> Bool {
        let canvas = v.model.canvas, photo = canvas.imageFrame
        return photo.width > 40 && photo.minX >= canvas.insets.left - 1 && photo.maxX <= canvas.bounds.width - canvas.insets.right + 1
            && photo.minY >= canvas.insets.bottom - 1 && photo.maxY <= canvas.bounds.height - canvas.insets.top + 1
    }

    /// Stays within the screen's height, as macOS does. GitHub's Macs have only 768 points.
    private func resize(_ v: Viewer, _ width: CGFloat, _ height: CGFloat) async throws {
        let titleBar = v.window.frame.height - v.window.contentLayoutRect.height
        let size = CGSize(width: width, height: min(height, screen.visibleFrame.height - titleBar))
        v.window.setContentSize(size)
        try await v.until("canvas resized to \(size)") { v.model.canvas.bounds.size == size }
    }

    @Test func startsInFullScreenAndSwitchesWithF() async throws {
        let v = try Viewer(photos: 3, mode: nil); defer { v.close() }
        #expect(v.model.windowMode == .fullScreen)
        v.model.window = v.window
        try await v.open("IMG_2.jpg")
        v.press("f")
        #expect(v.window.mode == .window && v.window.styleMask.isSuperset(of: [.titled, .closable, .miniaturizable, .resizable]))
        #expect(v.window.frame.width < screen.frame.width && screen.visibleFrame.contains(v.window.frame))
        #expect(v.window.isMovable && v.window.canBecomeKey)
        #expect(!v.window.collectionBehavior.contains(.fullScreenPrimary) && v.window.collectionBehavior.contains(.fullScreenNone))
        v.press("f")
        #expect(v.window.mode == .fullScreen && v.window.styleMask == .borderless && v.window.canBecomeKey)
        #expect(v.window.frame.minX == screen.frame.minX && v.window.frame.width == screen.frame.width)
        #expect(v.window.frame.maxY == screen.visibleFrame.maxY)
        #expect(v.name == "IMG_2.jpg")
    }

    @Test func remembersTheModeAndTheWindowFrame() async throws {
        let v = try Viewer(photos: 1, mode: .window); defer { v.close() }
        let area = screen.visibleFrame
        let frame = NSRect(x: area.minX + 60, y: area.minY + 50, width: 800, height: 560)
        v.window.setFrame(frame, display: false)
        v.press("f")
        v.press("f")
        #expect(v.window.frame == frame)
        #expect(ViewerModel(defaults: v.defaults).windowMode == .window)
        v.press("f")
        #expect(ViewerModel(defaults: v.defaults).windowMode == .fullScreen)
        // A frame from a screen that is gone falls back to a sensible one.
        v.defaults.set(NSStringFromRect(NSRect(x: 90000, y: 90000, width: 900, height: 640)), forKey: "windowFrame")
        v.press("f")
        #expect(area.contains(v.window.frame))
    }

    @Test func switchingKeepsThePhotoEditsAndCrop() async throws {
        let v = try Viewer(photos: 3, mode: .window); defer { v.close() }
        try await v.open("IMG_2.jpg")
        v.press("e")
        v.model.rotateRight()
        v.model.setAdjustment(\.exposure, 0.4)
        v.press("c")
        v.model.setCropRatio(.square, swapped: false)
        let recipe = v.model.recipe, crop = v.model.crop
        for _ in 0..<2 {
            v.model.toggleWindowMode()
            try await v.until("canvas follows") { v.model.canvas.bounds.size == v.window.contentLayoutRect.size }
            #expect(v.model.recipe == recipe && v.model.crop == crop && v.model.isEditing && v.name == "IMG_2.jpg")
            #expect(v.model.cropOverlay.frame == v.model.canvas.bounds)
            #expect(v.model.cropOverlay.photoFrame == v.model.canvas.imageFrame)
            try await v.until("photo fits") { self.photoFits(v) }
        }
        #expect(v.model.hasUnsavedEdits(v.file("IMG_2.jpg")))
    }

    @Test func thePhotoFitsAtEverySize() async throws {
        let v = try Viewer(photos: 2, mode: .window); defer { v.close() }
        try v.write("IMG_1.jpg", width: 3000, height: 2000)
        try await v.open("IMG_1.jpg")
        #expect(v.window.contentMinSize == CGSize(width: 720, height: 500), "\(v.window.contentMinSize) \(v.window.minSize)")
        for editing in [false, true] {
            if v.model.isEditing != editing { v.press("e") }
            for (w, h) in [(1300.0, 860.0), (720, 500), (720, 900), (1500, 500)] {
                try await resize(v, w, h)
                try await v.until("fits at \(w)x\(h), editing \(editing)") { self.photoFits(v) }
            }
        }
    }

    @Test func slideshowPlaysInsideTheWindow() async throws {
        let v = try Viewer(photos: 3, mode: .window); defer { v.close() }
        try await v.open("IMG_1.jpg")
        let frame = v.window.frame
        v.press(" ", code: Viewer.space)
        #expect(v.model.isPlaying && v.window.frame == frame && v.window.styleMask.contains(.titled))
        try await v.until("countdown") { v.tick != nil }
        v.fireTimer()
        #expect(v.name == "IMG_2.jpg")
        // Switching while it plays covers the screen, menu bar included, and back.
        v.press("f")
        #expect(v.model.isPlaying && v.window.frame == screen.frame)
        v.press("f")
        #expect(v.model.isPlaying && v.window.frame == frame)
        v.press(" ", code: Viewer.space)
        #expect(!v.model.isPlaying && v.window.frame == frame)
    }

    @Test func aClickBesideThePhotoOnlyClosesFullScreen() async throws {
        let v = try Viewer(photos: 1, mode: .window); defer { v.close() }
        try v.write("IMG_1.jpg", width: 400, height: 1200)
        try await v.open("IMG_1.jpg")
        try await resize(v, 1200, 800)
        let titleBar = v.window.frame.height - v.window.contentLayoutRect.height
        v.click(x: 150, y: 150 + titleBar)
        #expect(v.closed == 0)
        v.press("", code: Viewer.escape)
        #expect(v.closed == 1)
    }

    @Test func theTitleBarNamesThePhotoAndShowsUnsavedEdits() async throws {
        let v = try Viewer(photos: 3, mode: .window); defer { v.close() }
        try await v.open("IMG_2.jpg")
        try await v.until("title") { v.window.title == "IMG_2.jpg" && v.window.subtitle == "2 of 3" }
        #expect(!v.window.isDocumentEdited)
        v.model.rotateRight()
        try await v.until("edited dot") { v.window.isDocumentEdited }
        v.model.undo()
        try await v.until("dot gone") { !v.window.isDocumentEdited }
    }

    @Test func theRedButtonGoesThroughTheUnsavedEditsCheck() {
        let delegate = AppDelegate()
        var closes = 0
        delegate.model.close = { closes += 1 }
        #expect(!delegate.windowShouldClose(NSWindow()) && closes == 1)
    }

    @Test func menuShortcutsAreUnique() {
        let items = MainMenu.build().items.flatMap { $0.submenu?.items ?? [] }.filter { !$0.keyEquivalent.isEmpty }
        let keys = items.map { "\($0.keyEquivalentModifierMask.rawValue)-\($0.keyEquivalent)" }
        #expect(Set(keys).count == keys.count)
        #expect(items.contains { $0.action == #selector(AppDelegate.toggleWindowMode) && $0.keyEquivalent == "f" })
    }
}
