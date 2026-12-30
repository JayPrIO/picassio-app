import AppKit
import PicassioKit
import SwiftUI

enum WindowMode: String {
    /// An ordinary window to move, resize and minimize.
    case window
    /// Covers the screen below the menu bar and dims the desktop. Unrelated to
    /// macOS full screen, which would move Picassio to a Space of its own.
    case fullScreen

    var other: WindowMode { self == .window ? .fullScreen : .window }
}

/// The one window Picassio has. It changes its frame and style between modes,
/// so the photo, zoom and unsaved edits carry over untouched.
final class ViewerWindow: NSWindow {
    /// What the title bar shows in window mode.
    struct Caption: Equatable {
        var url: URL?
        var position = ""
        var isEdited = false
    }

    var onKey: (NSEvent) -> Bool = { _ in false }
    var onMouseMoved: () -> Void = {}
    private(set) var mode: WindowMode
    private var isPlaying = false
    private let defaults: UserDefaults
    private static let frameKey = "windowFrame"
    /// Room for the photo, the controls and the edit panel together.
    private static let smallest = CGSize(width: 720, height: 500)

    init(content: some View, mode: WindowMode, on screen: NSScreen, defaults: UserDefaults) {
        self.mode = mode
        self.defaults = defaults
        super.init(contentRect: screen.frame, styleMask: Self.style(for: mode), backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua)
        animationBehavior = .none
        titlebarAppearsTransparent = true
        title = "Picassio"
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        // As the content view itself, the host would clear the minimum size.
        let container = NSView(frame: screen.frame)
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        contentView = container
        applyMode(on: screen)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        mode == .fullScreen ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }

    // MARK: Modes

    func setMode(_ new: WindowMode) {
        guard new != mode, let screen = screen ?? NSScreen.main else { return }
        rememberFrame()
        mode = new
        applyMode(on: screen)
        applyPresentation()
    }

    /// Playing in full screen covers the menu bar too. In a window it stays put.
    func setPlaying(_ on: Bool) {
        isPlaying = on
        applyBackground()
        fitScreen()
        applyPresentation()
    }

    private static func style(for mode: WindowMode) -> NSWindow.StyleMask {
        mode == .window ? [.titled, .closable, .miniaturizable, .resizable] : [.borderless]
    }

    private func applyMode(on screen: NSScreen) {
        styleMask = Self.style(for: mode)
        let windowed = mode == .window
        contentMinSize = Self.smallest
        isMovable = windowed
        hasShadow = windowed
        isOpaque = windowed
        // The green button enlarges the window instead of making a Space.
        collectionBehavior = windowed ? [.fullScreenNone] : [.fullScreenNone, .moveToActiveSpace]
        applyBackground()
        if windowed { setFrame(windowFrame(on: screen), display: true) } else { fit(screen) }
    }

    private func applyBackground() {
        backgroundColor = switch (mode, isPlaying) {
        case (_, true): .black
        case (.window, false): NSColor(white: 0.1, alpha: 1)
        case (.fullScreen, false): NSColor.black.withAlphaComponent(0.82)
        }
    }

    /// Follows the screen when it changes. A window keeps the size it was given.
    func fitScreen() {
        if mode == .fullScreen, let screen = screen ?? NSScreen.main { fit(screen) }
    }

    private func fit(_ screen: NSScreen) {
        var frame = screen.frame
        if !isPlaying { frame.size.height = screen.visibleFrame.maxY - frame.minY }
        setFrame(frame, display: true)
    }

    /// In full screen the Dock would cover the controls, so it hides.
    func applyPresentation() {
        guard NSApp.isActive else { return }
        NSApp.presentationOptions = switch (mode, isPlaying) {
        case (.window, _): []
        case (.fullScreen, false): [.autoHideDock]
        case (.fullScreen, true): [.autoHideDock, .autoHideMenuBar]
        }
    }

    // MARK: Window frame

    func rememberFrame() {
        if mode == .window { defaults.set(NSStringFromRect(frame), forKey: Self.frameKey) }
    }

    /// Where the window was last time, if that is still on this screen.
    private func windowFrame(on screen: NSScreen) -> NSRect {
        let area = screen.visibleFrame
        if let text = defaults.string(forKey: Self.frameKey) {
            let saved = NSRectFromString(text)
            let onThisScreen = area.contains(CGPoint(x: saved.midX, y: saved.midY))
            if onThisScreen, saved.width >= Self.smallest.width, saved.height >= Self.smallest.height {
                let size = CGSize(width: min(saved.width, area.width), height: min(saved.height, area.height))
                return NSRect(x: min(max(saved.minX, area.minX), area.maxX - size.width),
                              y: min(max(saved.minY, area.minY), area.maxY - size.height),
                              width: size.width, height: size.height)
            }
        }
        let size = CGSize(width: min(1280, area.width * 0.85), height: min(880, area.height * 0.85))
        return NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height).integral
    }

    func show(_ caption: Caption) {
        title = caption.url?.lastPathComponent ?? "Picassio"
        subtitle = caption.position
        representedURL = caption.url
        isDocumentEdited = caption.isEdited
    }

    // MARK: Events

    /// Keys come here first, so a focused slider can't swallow the arrows.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown where attachedSheet == nil && onKey(event): return
        case .mouseMoved, .leftMouseDragged, .leftMouseDown, .scrollWheel: onMouseMoved()
        default: break
        }
        super.sendEvent(event)
    }
}
