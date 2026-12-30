import AppKit
import PicassioKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    let model = ViewerModel()
    private(set) var window: ViewerWindow?
    private let prompter = SheetPrompter()
    private var openedSomething = false
    private var closingConfirmed = false

    // MARK: Launching and opening

    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSApp.activate()
        // Files opened from Finder arrive around now. Ask only if none did.
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            if !openedSomething { openDocument(nil) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) { open(urls.filter(\.isFileURL)) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if window == nil { openDocument(nil) }
        return true
    }

    private func open(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        openedSomething = true
        showWindow()
        Task {
            await model.open(urls)
            guard model.photos.isEmpty else { return }
            _ = await prompter.ask(
                model.accessDenied ? "Picassio can’t open this folder" : "There are no photos in this folder",
                model.accessDenied
                    ? "Allow access in System Settings > Privacy & Security > Files & Folders, then try again."
                    : "Choose a folder or photo that Picassio can show.",
                buttons: ["OK"]
            )
            openDocument(nil)
        }
    }

    private func showWindow() {
        if window == nil {
            let mouse = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
            let window = ViewerWindow(content: ViewerView(model: model), mode: model.windowMode, on: screen, defaults: .standard)
            window.delegate = self
            window.onKey = { [model] in model.handleKey($0) }
            window.onMouseMoved = { [model] in model.pointerMoved() }
            model.window = window
            prompter.window = window
            model.prompter = prompter
            self.window = window
        }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window?.applyPresentation()
    }

    func applicationDidBecomeActive(_ notification: Notification) { window?.applyPresentation() }
    @objc private func screensChanged() { window?.fitScreen() }

    // MARK: Closing

    /// The red button quits like Esc does, after asking about unsaved edits.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.close()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { window?.rememberFrame() }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if closingConfirmed || model.unsavedPhotos.isEmpty && !model.isSaving { return .terminateNow }
        guard !model.isSaving, window?.attachedSheet == nil else { return .terminateCancel }
        // Ask first, then quit for real.
        Task {
            guard await model.confirmClosing() else { return }
            closingConfirmed = true
            NSApp.terminate(nil)
        }
        return .terminateCancel
    }

    // MARK: Menu actions

    @objc func openDocument(_ sender: Any?) {
        model.slideshow.pause()
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .rawImage]
        panel.message = "Choose a photo or a folder of photos."
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self else { return }
            if response == .OK { self.open(panel.urls) } else if self.model.photos.isEmpty { NSApp.terminate(nil) }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: finish) } else { panel.begin(completionHandler: finish) }
    }

    @objc func closeViewer(_ sender: Any?) { NSApp.terminate(nil) }
    @objc func saveDocument(_ sender: Any?) { Task { await model.save() } }
    @objc func saveDocumentAs(_ sender: Any?) { Task { await model.saveAs() } }
    @objc func exportPhotos(_ sender: Any?) { model.startExport() }
    @objc func undoEdit(_ sender: Any?) { model.undo() }
    @objc func redoEdit(_ sender: Any?) { model.redo() }
    @objc func resetEdits(_ sender: Any?) { model.resetEdits() }
    @objc func toggleEditPanel(_ sender: Any?) { model.toggleEditing() }
    @objc func autoFix(_ sender: Any?) { model.autoFix() }
    @objc func cropPhoto(_ sender: Any?) { model.startCrop() }
    @objc func rotateRight(_ sender: Any?) { model.rotateRight() }
    @objc func rotateLeft(_ sender: Any?) { model.rotateLeft() }
    @objc func flipHorizontal(_ sender: Any?) { model.flipHorizontal() }
    @objc func flipVertical(_ sender: Any?) { model.flipVertical() }
    @objc func zoomIn(_ sender: Any?) { model.canvas.zoom(by: 1.25) }
    @objc func zoomOut(_ sender: Any?) { model.canvas.zoom(by: 0.8) }
    @objc func zoomToFit(_ sender: Any?) { model.canvas.zoomToFit() }
    @objc func actualSize(_ sender: Any?) { model.canvas.zoomToActualPixels() }
    @objc func nextPhoto(_ sender: Any?) { model.next() }
    @objc func previousPhoto(_ sender: Any?) { model.previous() }
    @objc func toggleWindowMode(_ sender: Any?) { model.toggleWindowMode() }
    @objc func toggleSlideshow(_ sender: Any?) { model.togglePlaying() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard window?.attachedSheet == nil else { return false }
        let ready = model.canEdit
        switch item.action {
        case #selector(saveDocument): return model.canSave
        case #selector(undoEdit): return ready && model.history.canUndo
        case #selector(redoEdit): return ready && model.history.canRedo
        case #selector(resetEdits): return ready && model.history.hasEdits
        case #selector(toggleEditPanel):
            item.title = model.isEditing ? "Hide Edit Panel" : "Show Edit Panel"
            return ready || model.isEditing
        case #selector(saveDocumentAs), #selector(exportPhotos), #selector(autoFix),
             #selector(rotateRight), #selector(rotateLeft), #selector(flipHorizontal), #selector(flipVertical):
            return ready
        case #selector(cropPhoto), #selector(zoomIn), #selector(zoomOut), #selector(zoomToFit), #selector(actualSize):
            return ready && model.crop == nil
        case #selector(nextPhoto), #selector(previousPhoto):
            return model.canPlay && model.crop == nil && model.export == nil && !model.isSaving
        case #selector(toggleWindowMode):
            item.title = model.windowMode == .window ? "Switch to Full Screen" : "Switch to Window"
            return window?.isMiniaturized == false
        case #selector(toggleSlideshow):
            item.title = model.isPlaying ? "Pause Slideshow" : "Play Slideshow"
            return model.canPlay && model.crop == nil && model.export == nil && !model.isSaving
        default: return true
        }
    }
}
