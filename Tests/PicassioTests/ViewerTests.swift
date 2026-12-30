import AppKit
import PicassioKit
import Testing
@testable import Picassio

@MainActor @Suite(.serialized) struct ViewerTests {
    @Test func openingAPhotoLoadsTheFolderPaused() async throws {
        let v = try Viewer(photos: 12); defer { v.close() }
        try await v.open("IMG_10.jpg")
        #expect(v.model.photos.count == 12 && v.model.index == 9 && !v.model.isPlaying && v.tick == nil)
        v.press("", code: Viewer.right); #expect(v.name == "IMG_11.jpg")
        v.press("", code: Viewer.right); v.press("", code: Viewer.right); #expect(v.name == "IMG_1.jpg")
        v.press("", code: Viewer.left); #expect(v.name == "IMG_12.jpg")
        v.press("", code: 115); #expect(v.name == "IMG_1.jpg")
        v.press("", code: 119); #expect(v.name == "IMG_12.jpg")
        #expect(!v.model.isPlaying)
    }

    @Test(arguments: [0, 2]) func openingALinkToAFolderShowsItsPhotos(_ count: Int) async throws {
        let v = try Viewer(photos: count); defer { v.close() }
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("picassio-link-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: v.folder)
        defer { try? FileManager.default.removeItem(at: link) }
        await v.model.open([link])
        #expect(v.model.photos.count == count && v.model.index == 0 && !v.model.accessDenied)
        if count > 0 { #expect(v.name == "IMG_1.jpg") } else { #expect(v.model.stage == .empty) }
    }

    @Test func slideshowStartsHereAndLoops() async throws {
        let v = try Viewer(photos: 3); defer { v.close() }
        try await v.open("IMG_2.jpg")
        v.press(" ", code: Viewer.space)
        #expect(v.model.isPlaying && v.name == "IMG_2.jpg")
        for expected in ["IMG_3.jpg", "IMG_1.jpg", "IMG_2.jpg"] {
            try await v.until("countdown") { v.tick != nil }
            v.fireTimer()
            #expect(v.name == expected)
        }
        try await v.until("countdown") { v.tick != nil }
        v.press("", code: Viewer.right)
        #expect(v.name == "IMG_3.jpg" && v.model.isPlaying)
        v.press(" ", code: Viewer.space)
        #expect(!v.model.isPlaying && v.tick == nil)
        v.press("", code: Viewer.left)
        #expect(v.name == "IMG_2.jpg")
    }

    @Test func slideshowSkipsABrokenPhoto() async throws {
        let v = try Viewer(photos: 3); defer { v.close() }
        try Data("junk".utf8).write(to: v.file("IMG_2.jpg"))
        try await v.open("IMG_1.jpg")
        v.press(" ", code: Viewer.space)
        try await v.until("countdown") { v.tick != nil }
        v.fireTimer()
        try await v.until("skipped") { v.name == "IMG_3.jpg" && v.model.stage == .ready }
        #expect(v.model.isPlaying)
    }

    @Test func editsStayInMemoryUntilSaved() async throws {
        let v = try Viewer(photos: 3); defer { v.close() }
        let url = v.file("IMG_1.jpg"), before = try Data(contentsOf: url)
        try await v.open("IMG_1.jpg")
        v.model.rotateRight()
        try await v.until("turned") { v.model.canvas.imageSize == CGSize(width: 400, height: 600) }
        #expect(v.model.hasUnsavedEdits(url))
        v.press("", code: Viewer.right); v.press("", code: Viewer.left)
        try await v.until("still turned") { v.model.canvas.imageSize == CGSize(width: 400, height: 600) }
        #expect(try Data(contentsOf: url) == before)
        #expect(await v.model.save())
        #expect(try Data(contentsOf: url) != before)
        #expect(!v.model.hasUnsavedEdits(url) && !v.model.history.hasEdits)
        try await v.until("reloaded") { v.model.stage == .ready }
        #expect(v.model.canvas.imageSize == CGSize(width: 400, height: 600))
        #expect(v.prompter.questions.isEmpty && v.prompter.reasons.isEmpty)
    }

    @Test func undoRedoAndReset() async throws {
        let v = try Viewer(photos: 1); defer { v.close() }
        try await v.open("IMG_1.jpg")
        for value in stride(from: 0.1, through: 1, by: 0.1) { v.model.setAdjustment(\.exposure, value) }
        v.model.endSliderDrag()
        v.model.flipHorizontal()
        v.model.undo(); #expect(v.model.recipe.orientation == .identity && v.model.recipe.adjustments.exposure > 0.9)
        v.model.undo(); #expect(!v.model.history.hasEdits)
        v.model.redo(); v.model.redo(); #expect(v.model.recipe.orientation != .identity)
        v.model.resetEdits(); #expect(!v.model.history.hasEdits)
        v.model.undo(); #expect(v.model.recipe.orientation != .identity)
    }

    @Test func cropWithTheKeyboardAndMouse() async throws {
        let v = try Viewer(photos: 2); defer { v.close() }
        try await v.open("IMG_1.jpg")
        v.press("c")
        #expect(v.model.crop != nil && v.model.isEditing)
        v.press("", code: Viewer.right); #expect(v.name == "IMG_1.jpg")
        v.press("", code: Viewer.escape); #expect(v.model.crop == nil && !v.model.history.hasEdits && v.model.isEditing)

        v.press("c")
        try await Task.sleep(for: .milliseconds(400))
        let f = v.model.canvas.convert(v.model.canvas.imageFrame, to: nil), height = v.window.frame.height
        // Drag the bottom-right handle to the middle of the photo.
        v.click(x: f.maxX, y: height - f.minY, dragTo: CGPoint(x: f.midX, y: height - f.midY))
        let rect = try #require(v.model.crop?.rect)
        #expect(abs(rect.maxX - 0.5) < 0.02 && abs(rect.maxY - 0.5) < 0.02 && rect.minX == 0)
        v.model.rotateRight()
        #expect(abs((v.model.crop?.rect.minX ?? 0) - 0.5) < 0.02)
        v.press("\r", code: Viewer.enter)
        try await v.until("cropped") { v.model.canvas.imageSize.width < 210 && v.model.canvas.imageSize.width > 190 }
        #expect(abs(v.model.canvas.imageSize.height - 300) < 8)
    }

    @Test func savingAppliesAnOpenCropFrame() async throws {
        let v = try Viewer(photos: 1); defer { v.close() }
        try await v.open("IMG_1.jpg")
        v.press("c")
        v.model.setCropRatio(.square, swapped: false)
        #expect(v.model.canSave)
        #expect(await v.model.save())
        try await v.until("reloaded") { v.model.stage == .ready }
        #expect(v.model.canvas.imageSize == CGSize(width: 400, height: 400))
    }

    @Test func openingAnotherPhotoMidCropRemovesTheFrame() async throws {
        let v = try Viewer(photos: 2); defer { v.close() }
        try await v.open("IMG_1.jpg")
        v.press("c")
        #expect(v.model.cropOverlay.superview != nil)
        try await v.open("IMG_2.jpg")
        #expect(v.model.crop == nil && v.model.cropOverlay.superview == nil)
    }

    @Test func replacingAPhotoInTheFolderReloadsIt() async throws {
        let v = try Viewer(photos: 2); defer { v.close() }
        try await v.open("IMG_1.jpg")
        try await v.until("folder listed") { v.model.photos.count == 2 }
        v.model.rotateRight()
        v.prompter.location = v.file("IMG_2.jpg")
        #expect(await v.model.saveAs())
        try await v.until("reloaded") { v.model.stage == .ready }
        #expect(v.name == "IMG_2.jpg" && v.model.photos.count == 2 && v.model.unsavedPhotos.isEmpty)
        #expect(v.model.versions[v.file("IMG_2.jpg")] == 1 || v.model.versions.count == 1)
        #expect(v.model.canvas.imageSize == CGSize(width: 400, height: 600))
    }

    @Test func escapeBacksOutOneStepAtATime() async throws {
        let v = try Viewer(photos: 2); defer { v.close() }
        try await v.open("IMG_1.jpg")
        v.press("e"); v.press("c")
        v.press("", code: Viewer.escape); #expect(v.model.crop == nil && v.model.isEditing && v.closed == 0)
        v.press("", code: Viewer.escape); #expect(!v.model.isEditing && v.closed == 0)
        v.press(" ", code: Viewer.space)
        v.press("", code: Viewer.escape); #expect(!v.model.isPlaying && v.closed == 0)
        v.model.startExport()
        v.press("", code: Viewer.escape); #expect(v.model.export == nil && v.closed == 0)
        v.press("", code: Viewer.escape); #expect(v.closed == 1)
    }

    @Test func clicksReachTheRightThing() async throws {
        let v = try Viewer(photos: 3); defer { v.close() }
        try await v.open("IMG_2.jpg")
        try await v.until("folder listed") { v.model.photos.count == 3 }
        try await Task.sleep(for: .milliseconds(400))
        v.click(x: 720, y: 380); #expect(v.closed == 0)
        v.click(x: 1402, y: 386); try await v.until("next") { v.name == "IMG_3.jpg" }
        v.click(x: 38, y: 386); try await v.until("previous") { v.name == "IMG_2.jpg" }
        #expect(v.closed == 0)
        v.click(x: 200, y: 200); #expect(v.closed == 1)
        v.press("e")
        try await Task.sleep(for: .milliseconds(400))
        v.click(x: 150, y: 200); #expect(v.closed == 1, "an open edit panel guards against stray clicks")
    }

    @Test func zoomingInLoadsFullDetail() async throws {
        let v = try Viewer(); defer { v.close() }
        try v.write("big.jpg", width: 12000, height: 6000)
        try await v.open("big.jpg")
        #expect(v.model.canvas.imageSize == CGSize(width: 12000, height: 6000))
        v.press("1")
        #expect(v.model.zoom.percent == 100 && v.model.canvas.isZoomedIn)
        let layer = try #require(v.model.canvas.layer?.sublayers?.first)
        try await v.until("detail") { layer.sublayers?.isEmpty == false }
        let detail = try #require(layer.sublayers?.first)
        #expect(detail.contents != nil && detail.frame.width < layer.bounds.width / 2)
        v.press("0")
        #expect(!v.model.canvas.isZoomedIn)
    }

    @Test func rawAndLockedFilesAskForANewName() async throws {
        let v = try Viewer(photos: 1); defer { v.close() }
        try v.write("shot.tiff")
        try FileManager.default.moveItem(at: v.file("shot.tiff"), to: v.file("shot.arw"))
        let before = try Data(contentsOf: v.file("shot.arw"))
        try await v.open("shot.arw")
        try await Task.sleep(for: .milliseconds(300)) // past the quick preview, to the final one
        #expect(v.model.stage == .ready)
        v.model.rotateRight()
        #expect(await v.model.save() == false)
        #expect(v.prompter.reasons.count == 1 && v.prompter.reasons[0]?.contains("RAW") == true)
        #expect(v.model.hasUnsavedEdits(v.file("shot.arw")), "backing out keeps the edits")
        v.prompter.location = v.file("shot.jpg")
        #expect(await v.model.save(), "\(v.prompter.questions)")
        #expect(v.name == "shot.jpg" && v.model.photos.count == 3 && v.model.unsavedPhotos.isEmpty)
        #expect(try Data(contentsOf: v.file("shot.arw")) == before)
    }

    @Test func savingElsewhereKeepsTheOriginalOpen() async throws {
        let v = try Viewer(photos: 2); defer { v.close() }
        let other = v.folder.appendingPathComponent("other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try await v.open("IMG_1.jpg")
        v.model.rotateRight()
        v.prompter.location = other.appendingPathComponent("copy.png")
        #expect(await v.model.saveAs())
        #expect(v.name == "IMG_1.jpg" && v.model.photos.count == 2)
        #expect(v.model.history.hasEdits && v.model.unsavedPhotos.isEmpty)
        #expect(FileManager.default.fileExists(atPath: other.appendingPathComponent("copy.png").path))
    }

    @Test func closingAsksAboutEveryUnsavedPhoto() async throws {
        let v = try Viewer(photos: 3); defer { v.close() }
        #expect(await v.model.confirmClosing())
        #expect(v.prompter.questions.isEmpty)
        try await v.open("IMG_1.jpg")
        let before = try ["IMG_1.jpg", "IMG_2.jpg"].map { try Data(contentsOf: v.file($0)) }
        v.model.rotateRight()
        v.press("", code: Viewer.right)
        try await v.until("shown") { v.model.stage == .ready }
        v.model.setAdjustment(\.brightness, 0.4)
        #expect(v.model.unsavedPhotos.count == 2)
        v.prompter.answers = [1]
        #expect(await v.model.confirmClosing() == false)
        v.prompter.answers = [2]
        #expect(await v.model.confirmClosing())
        #expect(try ["IMG_1.jpg", "IMG_2.jpg"].map { try Data(contentsOf: v.file($0)) } == before)
        v.prompter.answers = [0]
        #expect(await v.model.confirmClosing())
        #expect(v.model.unsavedPhotos.isEmpty)
        let after = try ["IMG_1.jpg", "IMG_2.jpg"].map { try Data(contentsOf: v.file($0)) }
        #expect(after[0] != before[0] && after[1] != before[1])
        #expect(v.prompter.questions.allSatisfy { $0.contains("2 photos") })
    }

    @Test func warnsWhenAnotherAppChangedTheFile() async throws {
        let v = try Viewer(photos: 1); defer { v.close() }
        try await v.open("IMG_1.jpg")
        v.model.rotateRight()
        try v.write("IMG_1.jpg", shade: 0.9, width: 300, height: 200)
        let changed = try Data(contentsOf: v.file("IMG_1.jpg"))
        v.prompter.answers = [0]
        #expect(await v.model.save() == false)
        #expect(v.prompter.questions.first?.contains("changed by another app") == true)
        #expect(try Data(contentsOf: v.file("IMG_1.jpg")) == changed)
        v.prompter.answers = [1]
        #expect(await v.model.save())
    }

    @Test func exportsTheWholeFolderWithEdits() async throws {
        let v = try Viewer(photos: 4); defer { v.close() }
        try await v.open("IMG_1.jpg")
        try await v.until("folder listed") { v.model.photos.count == 4 }
        v.model.rotateRight()
        let out = v.folder.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        v.prompter.location = out
        v.model.startExport()
        let job = try #require(v.model.export)
        job.wholeFolder = true
        job.options.format = .heic
        await v.model.runExport()
        #expect(v.model.export == nil && v.model.toast?.contains("Exported 4 photos") == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: out.path).sorted() == (1...4).map { "IMG_\($0).heic" })
        let first = try await v.model.loader.preview(out.appendingPathComponent("IMG_1.heic"), maxPixel: 2000)
        #expect(first.fullSize == CGSize(width: 400, height: 600))
        #expect(v.model.unsavedPhotos.count == 1, "exporting is not saving")
    }

    @Test func playingCoversTheMenuBar() async throws {
        let v = try Viewer(photos: 2, mode: .fullScreen); defer { v.close() }
        let screen = try #require(NSScreen.main)
        try await v.open("IMG_1.jpg")
        v.press(" ", code: Viewer.space)
        #expect(v.window.frame == screen.frame)
        v.press(" ", code: Viewer.space)
        #expect(v.window.frame.maxY == screen.visibleFrame.maxY && v.window.frame.minY == screen.frame.minY)
    }
}

/// Set PICASSIO_MANY to a folder with 1,000 or more photos to run this.
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["PICASSIO_MANY"] != nil))
struct LargeFolderTests {
    @Test func staysQuickInALargeFolder() async throws {
        let v = try Viewer(); defer { v.close() }
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICASSIO_MANY"]!)
        let first = try #require(try PhotoFolder.list(folder).first)
        let clock = ContinuousClock()
        let start = clock.now
        await v.model.open([first])
        try await v.until("shown and listed") { v.model.stage == .ready && v.model.photos.count >= 1000 }
        let opened = clock.now - start
        var slowest = Duration.zero
        for _ in 0..<60 {
            let pressed = clock.now
            v.press("", code: Viewer.right)
            v.window.contentView?.layoutSubtreeIfNeeded()
            try await v.until("next") { v.model.stage == .ready }
            slowest = max(slowest, clock.now - pressed)
        }
        #expect(v.model.index == 60)
        // Holding the arrow key: only the last photo has to load.
        for _ in 0..<300 { v.press("", code: Viewer.right) }
        try await v.until("settled") { v.model.stage == .ready }
        #expect(v.model.index == 360)
        print("PERF opened \(opened), slowest step \(slowest), 360 steps \(clock.now - start)")
        #expect(opened < .seconds(2) && slowest < .milliseconds(400))
    }
}
