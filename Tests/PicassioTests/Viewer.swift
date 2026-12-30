import AppKit
import ImageIO
import PicassioKit
import Testing
import UniformTypeIdentifiers
@testable import Picassio

/// Answers prompts the way the test says to, and remembers them.
@MainActor final class ScriptedPrompter: Prompting {
    var answers: [Int] = []
    var location: URL?
    private(set) var questions: [String] = []
    private(set) var reasons: [String?] = []
    func ask(_ title: String, _ text: String, buttons: [String]) async -> Int {
        questions.append(title)
        return answers.isEmpty ? -1 : answers.removeFirst()
    }
    func saveLocation(for url: URL, reason: String?) async -> URL? { reasons.append(reason); return location }
    func exportFolder(startingAt folder: URL) async -> URL? { location }
}

/// The real window and view model, invisible, with a clock the test moves.
@MainActor final class Viewer {
    let folder: URL
    let model: ViewerModel
    let window: ViewerWindow
    let defaults: UserDefaults
    private let defaultsName = "picassio-tests-\(UUID().uuidString)"
    let prompter = ScriptedPrompter()
    private(set) var closed = 0
    private(set) var tick: (@MainActor () -> Void)?

    /// - Parameter mode: nil keeps the window at a fixed size off screen and
    ///   unknown to the model. Otherwise it is a real, invisible window.
    init(photos: Int = 0, mode: WindowMode? = nil) throws {
        defaults = UserDefaults(suiteName: defaultsName)!
        if let mode { defaults.set(mode.rawValue, forKey: "windowMode") }
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("picassio-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        weak var viewer: Viewer?
        model = ViewerModel(slideshow: Slideshow(interval: 3) { _, action in
            MainActor.assumeIsolated { viewer?.tick = action }
            return { MainActor.assumeIsolated { viewer?.tick = nil } }
        }, defaults: defaults)
        window = ViewerWindow(content: ViewerView(model: model), mode: mode ?? .fullScreen, on: NSScreen.main!, defaults: defaults)
        window.onKey = { [model] in model.handleKey($0) }
        window.onMouseMoved = { [model] in model.pointerMoved() }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        if mode == nil {
            window.setFrame(CGRect(x: -20000, y: -20000, width: 1440, height: 870), display: false)
        } else {
            model.window = window
        }
        window.orderBack(nil)
        viewer = self
        model.prompter = prompter
        model.close = { viewer?.closed += 1 }
        for i in 0..<photos { try write("IMG_\(i + 1).jpg", shade: Double(i + 1) / Double(photos + 1)) }
    }

    func close() {
        window.orderOut(nil)
        defaults.removePersistentDomain(forName: defaultsName)
        try? FileManager.default.removeItem(at: folder)
    }

    func file(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// Left half red, right half gray.
    func write(_ name: String, shade: Double = 0.5, width: Int = 600, height: Int = 400) throws {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(CGColor(gray: shade, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.setFillColor(CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        let type = UTType(filenameExtension: file(name).pathExtension)!.identifier
        let out = CGImageDestinationCreateWithURL(file(name) as CFURL, type as CFString, 1, nil)!
        CGImageDestinationAddImage(out, c.makeImage()!, nil)
        #expect(CGImageDestinationFinalize(out))
    }

    func open(_ name: String) async throws {
        await model.open([file(name)])
        try await until("photo shown") { self.model.stage != .loading }
    }

    func fireTimer() { let t = tick; tick = nil; t?() }

    /// Sends a key the way AppKit does.
    func press(_ characters: String, code: UInt16 = 0, modifiers: NSEvent.ModifierFlags = []) {
        window.sendEvent(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
    }

    /// Clicks at a point measured from the window's top-left corner.
    func click(x: CGFloat, y: CGFloat, dragTo end: CGPoint? = nil) {
        let height = window.frame.height
        func send(_ type: NSEvent.EventType, _ p: CGPoint) {
            window.sendEvent(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: p.x, y: height - p.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
        send(.leftMouseDown, CGPoint(x: x, y: y))
        if let end { send(.leftMouseDragged, end) }
        send(.leftMouseUp, end ?? CGPoint(x: x, y: y))
    }

    static let left: UInt16 = 123, right: UInt16 = 124, space: UInt16 = 49, escape: UInt16 = 53, enter: UInt16 = 36

    func until(_ what: String, seconds: Double = 8, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { Issue.record("Timed out waiting for: \(what)"); return }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    var name: String { model.current?.lastPathComponent ?? "-" }

    func snapshot(_ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["PICASSIO_SNAPSHOTS"] else { return }
        // In window mode, include the title bar.
        let view = window.mode == .window ? window.contentView!.superview! : window.contentView!
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        let c = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Stand-in for the desktop behind the dimmed window.
        c.setFillColor(CGColor(red: 0.35, green: 0.5, blue: 0.7, alpha: 1)); c.fill(CGRect(origin: .zero, size: size))
        c.setFillColor(window.backgroundColor.cgColor); c.fill(CGRect(origin: .zero, size: size))
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        c.draw(rep.cgImage!, in: CGRect(origin: .zero, size: size))
        let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: folder).appendingPathComponent("\(name).png") as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(out, c.makeImage()!, nil)
        CGImageDestinationFinalize(out)
    }
}
