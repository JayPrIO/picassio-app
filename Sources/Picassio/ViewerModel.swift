import AppKit
import Observation
import PicassioKit

/// What the viewer is showing and doing. The single source of truth for the UI.
@MainActor @Observable
final class ViewerModel {
    enum Stage: Equatable { case empty, loading, ready, failed(String) }

    struct CropSession: Equatable {
        /// Unit rectangle in the photo as displayed, y down.
        var rect = CGRect(x: 0, y: 0, width: 1, height: 1)
        var ratio = CropRatio.free
        var swapped = false
    }

    // MARK: State

    private(set) var photos: [URL] = []
    private(set) var index = 0
    private(set) var stage = Stage.empty
    /// The photo is taking long enough to deserve a spinner.
    private(set) var isSlow = false
    /// The folder couldn't be listed, so there is nothing to page through.
    private(set) var accessDenied = false { didSet { updateInsets() } }
    private(set) var histories: [URL: EditHistory] = [:]
    /// Goes up when a file is rewritten, so its thumbnail reloads.
    private(set) var versions: [URL: Int] = [:]
    private(set) var isPlaying = false
    private(set) var windowMode: WindowMode
    private(set) var isSaving = false
    private(set) var zoom = PhotoCanvas.ZoomState()
    private(set) var toast: String?
    private(set) var crop: CropSession?
    var isEditing = false { didSet { updateInsets() } }
    var controlsVisible = true
    var export: ExportJob?

    @ObservationIgnored let canvas = PhotoCanvas()
    @ObservationIgnored let cropOverlay = CropOverlay()
    @ObservationIgnored let loader = ImageLoader()
    @ObservationIgnored let slideshow: Slideshow
    @ObservationIgnored weak var window: ViewerWindow?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var prompter: any Prompting = SheetPrompter()
    @ObservationIgnored var close: () -> Void = { NSApp.terminate(nil) }

    @ObservationIgnored private var preview: PhotoPreview?
    /// Goes up each time another photo (or a reloaded one) is shown.
    @ObservationIgnored private var visit = 0
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var spinnerTask: Task<Void, Never>?
    @ObservationIgnored private var prefetchTask: Task<Void, Never>?
    @ObservationIgnored private var detailTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var fullImage: (visit: Int, image: CIImage)?
    /// Each file as it was when it was last shown without unsaved edits.
    @ObservationIgnored private var fingerprints: [URL: FileFingerprint] = [:]
    @ObservationIgnored private var awake: NSObjectProtocol?
    @ObservationIgnored private var pointerOnControls = false

    @ObservationIgnored private let renderQueue = DecodeQueue(name: "render", width: 1)
    @ObservationIgnored let fileQueue = DecodeQueue(name: "files", width: 1)
    @ObservationIgnored private var renderGeneration = 0
    @ObservationIgnored private var shownGeneration = 0
    @ObservationIgnored private var renderLoop: Task<Void, Never>?

    init(slideshow: Slideshow? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        windowMode = defaults.string(forKey: "windowMode").flatMap(WindowMode.init) ?? .fullScreen
        let saved = defaults.double(forKey: "slideshowInterval")
        self.slideshow = slideshow ?? Slideshow(interval: saved > 0 ? saved : 3)
        self.slideshow.onAdvance = { [weak self] in self?.step(1, fade: true) }
        self.slideshow.onStateChange = { [weak self] in self?.slideshowChanged(playing: $0) }
        canvas.onBackgroundClick = { [weak self] in self?.backgroundClicked() }
        canvas.onZoomChange = { [weak self] in if self?.zoom != $0 { self?.zoom = $0 } }
        canvas.onDetailNeeded = { [weak self] in self?.renderDetail(area: $0, scale: $1) }
        canvas.onLayoutChange = { [weak self] in self?.layoutCropOverlay() }
        cropOverlay.onChange = { [weak self] in self?.crop?.rect = $0 }
        updateInsets()
    }

    var current: URL? { photos.indices.contains(index) ? photos[index] : nil }
    var history: EditHistory { current.flatMap { histories[$0] } ?? EditHistory() }
    var recipe: EditRecipe { history.current }
    var canPlay: Bool { photos.count > 1 }
    /// An open crop frame counts: saving applies it.
    var canSave: Bool { canEdit && (history.hasEdits || crop != nil) }
    var canEdit: Bool { stage == .ready && !isSaving && export == nil }
    var unsavedPhotos: [URL] { histories.filter { $0.value.needsSaving }.map(\.key).sorted { $0.path < $1.path } }
    func hasUnsavedEdits(_ url: URL) -> Bool { histories[url]?.needsSaving ?? false }

    // MARK: Opening

    /// Shows the photo at once, then fills in the rest of its folder.
    func open(_ urls: [URL]) async {
        slideshow.pause()
        endCrop()
        export = nil
        let single = urls.count == 1 && !urls[0].hasDirectoryPath && !Self.isDirectory(urls[0]) ? urls[0] : nil
        if let single {
            photos = [single]
            accessDenied = false
            show(0)
        }
        // Off the main thread: macOS may ask for permission here.
        guard var folder = try? await fileQueue.run({ PhotoFolder.opening(urls) }) else { return }
        if let single {
            guard current == single, photos.count == 1 else { return }
            folder.photos[folder.startIndex] = single
            photos = folder.photos
            index = folder.startIndex
            accessDenied = folder.accessDenied
            prefetch()
        } else {
            photos = folder.photos
            accessDenied = folder.accessDenied
            if photos.isEmpty {
                stage = .empty
                canvas.clear()
            } else {
                show(folder.startIndex)
            }
        }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    // MARK: Moving between photos

    func next() { step(1) }
    func previous() { step(-1) }

    private func step(_ delta: Int, fade: Bool = false) {
        guard photos.count > 1, !isSaving, export == nil, crop == nil else { return }
        show((index + delta + photos.count) % photos.count, fade: fade)
    }

    func select(_ newIndex: Int) {
        guard photos.indices.contains(newIndex), newIndex != index, !isSaving, export == nil, crop == nil else { return }
        show(newIndex)
    }

    private var maxPixel: Int {
        let screen = window?.screen ?? NSScreen.main
        let size = screen?.frame.size ?? CGSize(width: 1920, height: 1080)
        return Int(max(size.width, size.height) * (screen?.backingScaleFactor ?? 2))
    }

    private func show(_ newIndex: Int, fade: Bool = false, keepZoom: Bool = false) {
        index = newIndex
        guard let url = current else { return }
        visit += 1
        let visit = visit, maxPixel = maxPixel
        loadTask?.cancel()
        spinnerTask?.cancel()
        detailTask?.cancel()
        endCrop()
        fullImage = nil
        preview = nil
        isSlow = false
        if !history.hasEdits { fingerprints[url] = FileFingerprint(url) }
        slideshow.photoChanging()

        if let ready = loader.cachedPreview(url, maxPixel: maxPixel) {
            present(ready, fade: fade, keepZoom: keepZoom)
            photoArrived()
            return
        }

        stage = .loading
        spinnerTask = Task { [weak self] in
            // Fast photos replace the last one directly, without a flash.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.visit == visit, self.preview == nil else { return }
            self.canvas.clear()
            self.isSlow = true
        }
        loadTask = Task { [weak self, loader] in
            if let quick = await loader.embeddedPreview(url, maxPixel: maxPixel), let self, self.visit == visit {
                self.present(quick, fade: fade, keepZoom: false)
            }
            do {
                let final = try await loader.preview(url, maxPixel: maxPixel)
                guard let self, self.visit == visit else { return }
                let replacing = self.preview != nil
                self.present(final, fade: fade && !replacing, keepZoom: replacing || keepZoom)
                self.photoArrived()
            } catch {
                guard let self, self.visit == visit, !(error is CancellationError) else { return }
                self.spinnerTask?.cancel()
                self.isSlow = false
                self.canvas.clear()
                self.stage = .failed(error.localizedDescription)
                self.prefetch()
                self.slideshow.photoFailed(outOf: self.photos.count)
            }
        }
    }

    private func present(_ preview: PhotoPreview, fade: Bool, keepZoom: Bool) {
        spinnerTask?.cancel()
        isSlow = false
        self.preview = preview
        stage = .ready
        refresh(fade: fade, keepZoom: keepZoom)
    }

    private func photoArrived() {
        slideshow.photoShown()
        prefetch()
    }

    private func prefetch() {
        prefetchTask?.cancel()
        guard photos.count > 1 else { return }
        let neighbors = [1, -1, 2].map { photos[(index + $0 + photos.count * 2) % photos.count] }
        prefetchTask = Task { [loader, maxPixel] in
            for url in neighbors where !Task.isCancelled { _ = try? await loader.preview(url, maxPixel: maxPixel) }
        }
    }

    // MARK: Drawing

    /// While cropping, the whole photo stays visible behind the frame.
    private var shownRecipe: EditRecipe {
        var shown = recipe
        if crop != nil { shown.crop = nil }
        return shown
    }

    private func refresh(fade: Bool = false, keepZoom: Bool = true) {
        guard let preview else { return }
        renderGeneration += 1
        let recipe = shownRecipe
        if recipe.isIdentity {
            shownGeneration = renderGeneration
            canvas.display(preview.image, size: preview.fullSize, keepZoom: keepZoom, fade: fade)
            return
        }
        startRendering(fade: fade, keepZoom: keepZoom)
    }

    /// Renders one frame at a time and always finishes with the newest recipe,
    /// so dragging a slider stays smooth without building a backlog.
    private func startRendering(fade: Bool, keepZoom: Bool) {
        guard renderLoop == nil else { return }
        renderLoop = Task { [weak self, renderQueue] in
            var (fade, keepZoom) = (fade, keepZoom)
            while let self, let preview = self.preview, self.shownGeneration < self.renderGeneration {
                let (generation, visit, recipe) = (self.renderGeneration, self.visit, self.shownRecipe)
                let image = try? await renderQueue.run { PhotoRenderer.shared.render(preview, recipe: recipe) }
                if visit == self.visit, generation > self.shownGeneration {
                    self.shownGeneration = generation
                    if let image = image ?? nil {
                        let size = EditPipeline.outputSize(recipe, source: preview.fullSize)
                        self.canvas.display(image, size: size, keepZoom: keepZoom, fade: fade)
                    }
                    fade = false
                    keepZoom = true
                } else if visit != self.visit {
                    keepZoom = false
                }
            }
            self?.renderLoop = nil
        }
    }

    /// Draws just the visible part from the full-resolution photo.
    private func renderDetail(area: CGRect, scale: CGFloat) {
        guard let url = current, stage == .ready else { return }
        detailTask?.cancel()
        let (visit, recipe, generation) = (visit, shownRecipe, renderGeneration)
        detailTask = Task { [weak self, loader, renderQueue] in
            let full: CIImage
            if let cached = self?.fullImage, cached.visit == visit {
                full = cached.image
            } else {
                guard let loaded = try? await loader.fullImage(url), let self, self.visit == visit else { return }
                self.fullImage = (visit, loaded)
                full = loaded
            }
            let result = try? await renderQueue.run { () -> (CGImage, CGRect)? in
                let edited = EditPipeline.apply(recipe, to: full)
                let size = edited.extent.size
                let wanted = CGRect(x: area.minX * size.width, y: (1 - area.maxY) * size.height,
                                    width: area.width * size.width, height: area.height * size.height)
                    .integral.intersection(edited.extent)
                guard !wanted.isEmpty else { return nil }
                let scaled = edited.cropped(to: wanted).clampedToExtent()
                    .transformed(by: CGAffineTransform(scaleX: scale, y: scale), highQualityDownsample: true)
                let output = CGRect(x: wanted.minX * scale, y: wanted.minY * scale,
                                    width: wanted.width * scale, height: wanted.height * scale).integral
                guard let image = PhotoRenderer.shared.render(scaled, rect: output, colorSpace: PhotoRenderer.displayP3) else { return nil }
                let (w, h) = (size.width * scale, size.height * scale)
                return (image, CGRect(x: output.minX / w, y: 1 - output.maxY / h, width: output.width / w, height: output.height / h))
            }
            guard !Task.isCancelled, let self, self.visit == visit, self.renderGeneration == generation,
                  let (image, drawn) = result ?? nil else { return }
            self.canvas.showDetail(image, area: drawn)
        }
    }

    private func updateInsets() {
        if isPlaying {
            canvas.insets = NSEdgeInsets()
        } else {
            // In a window the name is in the title bar, so the photo can start higher.
            let top: CGFloat = windowMode == .fullScreen || accessDenied ? 52 : 14
            canvas.insets = NSEdgeInsets(top: top, left: 76, bottom: 158, right: 76 + (isEditing ? EditPanel.width + 12 : 0))
        }
    }

    // MARK: Editing

    private func edit(group: String? = nil, _ change: (inout EditRecipe) -> Void) {
        guard canEdit, let url = current else { return }
        var history = history
        var recipe = history.current
        change(&recipe)
        guard recipe != history.current else { return }
        history.apply(recipe, group: group)
        histories[url] = history
        refresh()
    }

    private func turn(_ change: (inout PhotoOrientation) -> Void) {
        guard canEdit else { return }
        var step = PhotoOrientation.identity
        change(&step)
        if var session = crop {
            session.rect = step.apply(to: session.rect)
            if step.swapsAxes { session.swapped.toggle() }
            crop = session
        }
        edit { change(&$0.orientation) }
        syncCropOverlay()
    }

    func rotateRight() { turn { $0.rotateClockwise() } }
    func rotateLeft() { turn { $0.rotateCounterclockwise() } }
    func flipHorizontal() { turn { $0.flipHorizontal() } }
    func flipVertical() { turn { $0.flipVertical() } }

    func setStraighten(_ degrees: Double) { edit(group: "straighten") { $0.straighten = degrees } }

    func setAdjustment(_ key: WritableKeyPath<Adjustments, Double>, _ value: Double) {
        edit(group: "\(key)") { $0.adjustments[keyPath: key] = value }
    }

    /// The slider was let go, so the next drag undoes separately.
    func endSliderDrag() {
        guard let url = current else { return }
        histories[url]?.endGroup()
    }

    func autoFix() {
        guard let preview else { return }
        let sharpness = recipe.adjustments.sharpness
        // Judge only what is left after cropping.
        var framing = recipe
        framing.adjustments = Adjustments()
        guard let image = PhotoRenderer.shared.render(preview, recipe: framing) else { return }
        var fixed = AutoFix.adjustments(for: image)
        fixed.sharpness = sharpness
        edit { $0.adjustments = fixed }
    }

    func resetEdits() {
        endCrop()
        edit { $0 = EditRecipe() }
        refresh()
    }

    func undo() { changeHistory { $0.undo() } }
    func redo() { changeHistory { $0.redo() } }

    private func changeHistory(_ change: (inout EditHistory) -> Void) {
        guard canEdit, let url = current, var history = histories[url] else { return }
        endCrop()
        change(&history)
        histories[url] = history
        refresh()
    }

    // MARK: Cropping

    func startCrop() {
        guard canEdit, crop == nil else { return }
        slideshow.pause()
        isEditing = true
        crop = CropSession(rect: recipe.displayedCrop ?? CGRect(x: 0, y: 0, width: 1, height: 1))
        canvas.zoomToFit()
        refresh(keepZoom: false)
        cropOverlay.frame = canvas.bounds
        cropOverlay.autoresizingMask = [.width, .height]
        canvas.addSubview(cropOverlay)
        syncCropOverlay()
    }

    func applyCrop() {
        guard let session = crop else { return }
        endCrop()
        edit { $0.displayedCrop = session.rect }
        refresh(keepZoom: false)
    }

    func cancelCrop() {
        guard crop != nil else { return }
        endCrop()
        refresh(keepZoom: false)
    }

    func setCropRatio(_ ratio: CropRatio, swapped: Bool) {
        guard var session = crop else { return }
        session.ratio = ratio
        session.swapped = swapped
        crop = session
        syncCropOverlay()
        crop?.rect = CropGeometry.fit(session.rect, shape: cropOverlay.shape)
        syncCropOverlay()
    }

    private func endCrop() {
        guard crop != nil else { return }
        crop = nil
        cropOverlay.removeFromSuperview()
    }

    /// Size of the photo behind the crop frame, in pixels.
    var cropCanvasSize: CGSize {
        guard let preview else { return .zero }
        var whole = recipe
        whole.crop = nil
        return EditPipeline.outputSize(whole, source: preview.fullSize)
    }

    private func syncCropOverlay() {
        guard let session = crop else { return }
        let size = cropCanvasSize
        cropOverlay.shape = session.ratio.value(photo: size, swapped: session.swapped)
            .map { $0 * size.height / max(1, size.width) }
        cropOverlay.rect = session.rect
        layoutCropOverlay()
    }

    private func layoutCropOverlay() {
        if crop != nil { cropOverlay.photoFrame = canvas.imageFrame }
    }

    // MARK: Window mode

    func toggleWindowMode() {
        windowMode = windowMode.other
        defaults.set(windowMode.rawValue, forKey: "windowMode")
        window?.setMode(windowMode)
        updateInsets()
        pointerMoved()
    }

    var caption: ViewerWindow.Caption {
        .init(url: current, position: photos.count > 1 ? "\(index + 1) of \(photos.count)" : "",
              isEdited: !unsavedPhotos.isEmpty)
    }

    // MARK: Slideshow

    func togglePlaying() {
        if isPlaying { slideshow.pause() } else if canPlay, export == nil, !isSaving { slideshow.play() }
    }

    func setInterval(_ seconds: TimeInterval) {
        slideshow.interval = seconds
        defaults.set(seconds, forKey: "slideshowInterval")
    }

    private func slideshowChanged(playing: Bool) {
        if playing {
            cancelCrop()
            isEditing = false
            awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Playing a slideshow")
        } else if let awake {
            ProcessInfo.processInfo.endActivity(awake)
            self.awake = nil
        }
        isPlaying = playing
        window?.setPlaying(playing)
        canvas.zoomToFit()
        updateInsets()
        pointerMoved()
    }

    /// Shows the controls, and hides them again once the mouse rests.
    func pointerMoved() {
        if !controlsVisible { controlsVisible = true }
        idleTask?.cancel()
        guard isPlaying else { return }
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, let self, self.isPlaying, !self.pointerOnControls else { return }
            self.controlsVisible = false
            // In window mode the pointer may be busy in another app.
            if self.windowMode == .fullScreen { NSCursor.setHiddenUntilMouseMoves(true) }
        }
    }

    func pointer(onControls: Bool) {
        pointerOnControls = onControls
        pointerMoved()
    }

    // MARK: Input

    private func backgroundClicked() {
        if isPlaying { slideshow.pause() }
        else if windowMode == .fullScreen, crop == nil, !isEditing, export == nil { close() }
    }

    /// Steps back out of whatever is open, and finally closes the viewer.
    func escape() {
        if let export {
            if export.isRunning { export.cancel() } else { self.export = nil }
        } else if crop != nil { cancelCrop() }
        else if isPlaying { slideshow.pause() }
        else if isEditing { isEditing = false }
        else { close() }
    }

    /// Keys without ⌘. Returns true when the key was used.
    func handleKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if event.keyCode == 53 { escape(); return true }
        if export != nil { return false }
        if crop != nil {
            if event.keyCode == 36 || event.keyCode == 76 { applyCrop() }
            return true
        }
        switch event.keyCode {
        case 123: previous()
        case 124: next()
        case 115: select(0)
        case 119: select(photos.count - 1)
        case 49: if !event.isARepeat { togglePlaying() }
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "+", "=": canvas.zoom(by: 1.25)
            case "-", "_": canvas.zoom(by: 0.8)
            case "0": canvas.zoomToFit()
            case "1": canvas.zoomToActualPixels()
            case "e": toggleEditing()
            case "c": startCrop()
            case "f": if !event.isARepeat { toggleWindowMode() }
            default: return false
            }
        }
        return true
    }

    func toggleEditing() {
        if isEditing { cancelCrop() }
        else { slideshow.pause() }
        isEditing.toggle()
    }

    func notify(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    // MARK: After saving (see Saving.swift)

    func beginSaving() { slideshow.pause(); isSaving = true }
    func endSaving() { isSaving = false }
    func fingerprintBeforeEditing(_ url: URL) -> FileFingerprint? { fingerprints[url] }

    /// The edits are now part of the file itself.
    func editsWereSaved(in url: URL) {
        histories[url] = nil
        versions[url, default: 0] += 1
        if current == url { show(index, keepZoom: true) }
    }

    /// The edits went to another file. If it's in this folder, move on to it.
    func editsWereSaved(from url: URL, as copy: URL) {
        let folder = url.deletingLastPathComponent().resolvingSymlinksInPath()
        if let existing = photos.firstIndex(where: { $0.resolvingSymlinksInPath() == copy.resolvingSymlinksInPath() }) {
            histories[url] = nil
            histories[photos[existing]] = nil
            versions[photos[existing], default: 0] += 1
            show(existing)
        } else if copy.deletingLastPathComponent().resolvingSymlinksInPath() == folder {
            histories[url] = nil
            let position = PhotoFolder.insertionIndex(of: copy, in: photos)
            photos.insert(copy, at: position)
            show(position)
        } else {
            histories[url]?.markSaved()
        }
    }
}
