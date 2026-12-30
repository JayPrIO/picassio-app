import CoreImage
import Foundation
import ImageIO
import Testing
@testable import PicassioKit

/// One at a time: the AVIF encoder waits for a free thread in Swift's task pool,
/// and on a Mac with few cores these tests could take them all and hang.
@Suite(.serialized) struct WriterTests {
    private var turned: EditRecipe { var r = EditRecipe(); r.orientation.rotateClockwise(); return r }
    private var adjusted: EditRecipe {
        var r = EditRecipe()
        r.orientation.rotateClockwise()
        r.displayedCrop = CGRect(x: 0, y: 0, width: 1, height: 0.5)
        r.adjustments.exposure = 0.3
        return r
    }

    @Test(arguments: PhotoFormat.allCases)
    func savedFileMatchesThePreview(_ format: PhotoFormat) throws {
        let folder = try TestFolder(), url = folder.file("a.\(format.fileExtension)")
        Fixture.write([Fixture.corners()], type: format.type.identifier, to: url)
        #expect(ImageWriter.route(for: url) == .inPlace(format))
        let before = try Data(contentsOf: url)
        let preview = try PhotoFile(url).preview(maxPixel: 4000)
        let expected = Pixels(PhotoRenderer.shared.render(preview, recipe: adjusted)!)
        #expect(try Data(contentsOf: url) == before)

        try ImageWriter.save(url, recipe: adjusted)
        let saved = try Pixels(file: url)
        #expect(saved.width == 160 && saved.height == 120)
        #expect(saved.difference(from: expected) < 0.02)
        #expect(try PhotoFile(url).orientation == .up)
        #expect(folder.names == ["a.\(format.fileExtension)"])
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8] as [UInt32])
    func everyCameraOrientationSavesUpright(_ tag: UInt32) throws {
        let folder = try TestFolder()
        for (name, type) in [("a.jpg", "public.jpeg"), ("a.heic", "public.heic"), ("a.png", "public.png")] {
            let url = folder.file(name)
            Fixture.write([Fixture.corners()], type: type, to: url, properties: [kCGImagePropertyOrientation: tag])
            let before = try Pixels(file: url)
            #expect(before.corners == Pixels(uprightCorners(tag)).corners)
            for recipe in [turned, adjusted] {
                let copy = folder.file("copy-\(name)")
                try? FileManager.default.removeItem(at: copy)
                try FileManager.default.copyItem(at: url, to: copy)
                let expected = Pixels(PhotoRenderer.shared.render(try PhotoFile(copy).preview(maxPixel: 4000), recipe: recipe)!)
                try ImageWriter.save(copy, recipe: recipe)
                #expect(try Pixels(file: copy).difference(from: expected) < 0.02, "\(name) tag \(tag)")
            }
        }
    }

    private func uprightCorners(_ tag: UInt32) -> CGImage {
        let image = CIImage(cgImage: Fixture.corners()).oriented(CGImagePropertyOrientation(rawValue: tag)!)
        return PhotoRenderer.shared.render(image, colorSpace: Fixture.sRGB)!
    }

    @Test func rotatingAJPEGDoesNotRecompressIt() throws {
        let folder = try TestFolder(), url = folder.file("a.jpg")
        Fixture.write([Fixture.corners()], type: "public.jpeg", to: url, properties: Fixture.cameraData)
        let before = try rawPixels(url)
        try ImageWriter.save(url, recipe: turned)
        #expect(try rawPixels(url) == before)
        #expect(try PhotoFile(url).orientation == .right)
        #expect(try Pixels(file: url).corners == [.blue, .red, .yellow, .green])
    }

    private func rawPixels(_ url: URL) throws -> Data? { try PhotoFile(url).fullCGImage().dataProvider?.data as Data? }

    @Test func cameraDataProfileTagsAndDatesSurvive() throws {
        for (format, deep) in [(PhotoFormat.jpeg, false), (.heic, true), (.png, true), (.tiff, true)] {
            let folder = try TestFolder(), url = folder.file("a.\(format.fileExtension)")
            Fixture.write([Fixture.corners(space: Fixture.p3, deep: deep)], type: format.type.identifier, to: url, properties: Fixture.cameraData)
            let created = Date(timeIntervalSince1970: 1_500_000_000)
            try FileManager.default.setAttributes([.creationDate: created, .posixPermissions: 0o640], ofItemAtPath: url.path)
            try (url as NSURL).setResourceValue(["Holiday"], forKey: .tagNamesKey)

            try ImageWriter.save(url, recipe: adjusted)
            let file = try PhotoFile(url)
            let exif = file.properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
            let gps = file.properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
            let tiff = file.properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            #expect(exif?[kCGImagePropertyExifLensModel] as? String == "Test 35mm")
            #expect(exif?[kCGImagePropertyExifPixelXDimension] as? Int == 160)
            #expect(gps?[kCGImagePropertyGPSLatitude] as? Double == 12.5)
            #expect(tiff?[kCGImagePropertyTIFFModel] as? String == "TestCam")
            #expect(file.properties[kCGImagePropertyProfileName] as? String == "Display P3")
            #expect(deep ? file.bitDepth > 8 : file.bitDepth == 8, "\(format.name) depth \(file.bitDepth)")
            #expect(!file.hasAlpha)

            let fresh = URL(fileURLWithPath: url.path)
            let info = try FileManager.default.attributesOfItem(atPath: url.path)
            #expect(info[.creationDate] as? Date == created)
            #expect(info[.posixPermissions] as? Int == 0o640)
            #expect(try fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Holiday"])
        }
    }

    @Test func transparencyIsKeptOrTurnedWhite() throws {
        let folder = try TestFolder(), url = folder.file("a.png")
        Fixture.write([Fixture.halfTransparent()], type: "public.png", to: url)
        var options = ImageWriter.ExportOptions()
        for format in [PhotoFormat.png, .heic, .avif, .tiff] {
            options.format = format
            let out = try ImageWriter.export(url, recipe: EditRecipe(), options: options, to: folder.url)
            #expect(try Pixels(file: out).at(0.2, 0.5)[3] < 0.05, "\(format.name)")
        }
        options.format = .jpeg
        let jpeg = try ImageWriter.export(url, recipe: EditRecipe(), options: options, to: folder.url)
        #expect(try Pixels(file: jpeg).at(0.2, 0.5).allSatisfy { $0 > 0.97 })
    }

    @Test func hdrLayerFollowsTheCrop() throws {
        let folder = try TestFolder(), url = folder.file("a.heic")
        // Bright top half, dark bottom half, at half the photo's size.
        let map = Data((0..<80).flatMap { y in [UInt8](repeating: y < 40 ? 200 : 20, count: 120) })
        let info: [CFString: Any] = [
            kCGImageAuxiliaryDataInfoData: map,
            kCGImageAuxiliaryDataInfoDataDescription: ["Width": 120, "Height": 80, "BytesPerRow": 120, "PixelFormat": 0x4C303038],
        ]
        Fixture.write([Fixture.corners()], type: "public.heic", to: url, gainMap: info as CFDictionary)
        var r = EditRecipe(); r.crop = CGRect(x: 0, y: 0, width: 1, height: 0.5); r.orientation.rotateClockwise()
        try ImageWriter.save(url, recipe: r)
        let saved = CGImageSourceCopyAuxiliaryDataInfoAtIndex(try PhotoFile(url).source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any]
        let layout = try #require(saved?[kCGImageAuxiliaryDataInfoDataDescription] as? [String: Any])
        #expect(layout["Width"] as? Int == 40 && layout["Height"] as? Int == 120)
        let bytes = try #require(saved?[kCGImageAuxiliaryDataInfoData] as? Data)
        let row = try #require(layout["BytesPerRow"] as? Int)
        #expect(bytes[60 * row + 20] > 170)
    }

    @Test func someFilesAreNeverReplaced() throws {
        let folder = try TestFolder()
        func refuses(_ url: URL) -> Bool {
            guard case .saveAs = ImageWriter.route(for: url) else { return false }
            return (try? ImageWriter.save(url, recipe: turned)) == nil
        }
        Fixture.write([Fixture.corners()], type: "public.tiff", to: folder.file("fake.arw"))
        Fixture.write([Fixture.corners(), Fixture.corners()], type: "com.compuserve.gif", to: folder.file("anim.gif"))
        Fixture.write([Fixture.corners(), Fixture.corners()], type: "public.tiff", to: folder.file("pages.tiff"))
        Fixture.write([Fixture.corners()], type: "com.adobe.photoshop-image", to: folder.file("layers.psd"))
        // A 1×1 lossless WebP.
        try Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==")!.write(to: folder.file("web.webp"))
        try Data("not a photo".utf8).write(to: folder.file("broken.jpg"))
        for name in folder.names {
            let before = try Data(contentsOf: folder.file(name))
            #expect(refuses(folder.file(name)), "\(name)")
            #expect(try Data(contentsOf: folder.file(name)) == before)
        }
        #expect(throws: PhotoError.self) { try PhotoFile(folder.file("broken.jpg")).preview(maxPixel: 100) }
    }

    /// Stands in for a camera macOS can't develop: named .arw, but not real RAW.
    @Test func rawThatCannotBeDevelopedUsesItsStoredPicture() throws {
        let folder = try TestFolder(), url = folder.file("a.arw"), out = folder.file("a.jpg")
        Fixture.write([Fixture.corners()], type: "public.tiff", to: url)
        let before = try Data(contentsOf: url)
        let preview = try PhotoFile(url).preview(maxPixel: 120)
        #expect(preview.image.width == 120 && preview.fullSize == CGSize(width: 240, height: 160))
        try ImageWriter.save(url, recipe: turned, as: .jpeg, to: out)
        #expect(try Pixels(file: out).corners == [.blue, .red, .yellow, .green])
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func theRealTypeCountsNotTheExtension() throws {
        let folder = try TestFolder(), url = folder.file("really-a-png.jpg")
        Fixture.write([Fixture.corners()], type: "public.png", to: url)
        #expect(ImageWriter.route(for: url) == .inPlace(.png))
        try ImageWriter.save(url, recipe: adjusted)
        #expect(try PhotoFile(url).type == .png)
    }

    @Test func lockedFilesAreLeftAlone() throws {
        let folder = try TestFolder(), url = folder.file("a.jpg")
        Fixture.write([Fixture.corners()], type: "public.jpeg", to: url)
        let before = try Data(contentsOf: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        #expect(throws: PhotoError.notWritable("a.jpg")) { try ImageWriter.save(url, recipe: adjusted) }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: url.path)
        #expect(throws: PhotoError.notWritable("a.jpg")) { try ImageWriter.save(url, recipe: adjusted) }
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: url.path)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func savingThroughALinkKeepsTheLink() throws {
        let folder = try TestFolder(), url = folder.file("real.jpg"), link = folder.file("link.jpg")
        Fixture.write([Fixture.corners()], type: "public.jpeg", to: url)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        try ImageWriter.save(link, recipe: adjusted)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil)
        #expect(try Pixels(file: url).height == 120)
    }

    @Test func exportsConvertResizeAndNeverOverwrite() throws {
        let folder = try TestFolder(), url = folder.file("a.heic")
        Fixture.write([Fixture.corners()], type: "public.heic", to: url)
        let before = try Data(contentsOf: url)
        for format in PhotoFormat.available {
            var options = ImageWriter.ExportOptions()
            options.format = format; options.maxDimension = 120
            let first = try ImageWriter.export(url, recipe: turned, options: options, to: folder.url)
            let second = try ImageWriter.export(url, recipe: turned, options: options, to: folder.url)
            #expect(first != second)
            let pixels = try Pixels(file: first)
            #expect(pixels.width == 80 && pixels.height == 120)
            #expect(pixels.corners == [.blue, .red, .yellow, .green])
            #expect(try PhotoFile(first).type == format.type)
        }
        #expect(folder.names.contains("a 2.heic") && folder.names.contains("a 3.heic") && folder.names.contains("a 2.jpg"))
        #expect(try Data(contentsOf: url) == before)
        var options = ImageWriter.ExportOptions(); options.maxDimension = 5000
        let small = try ImageWriter.export(url, recipe: EditRecipe(), options: options, to: folder.url)
        #expect(try Pixels(file: small).width == 240)
    }

    @Test func saveAsReplacesTheChosenFile() throws {
        let folder = try TestFolder(), url = folder.file("a.png"), out = folder.file("b.jpg")
        Fixture.write([Fixture.corners()], type: "public.png", to: url)
        try Data("old".utf8).write(to: out)
        try ImageWriter.save(url, recipe: turned, as: .jpeg, to: out)
        #expect(try Pixels(file: out).corners == [.blue, .red, .yellow, .green])
        #expect(folder.names == ["a.png", "b.jpg"])
    }

    @Test func fingerprintNoticesChanges() throws {
        let folder = try TestFolder(), url = try folder.touch("a.jpg")
        let before = FileFingerprint(url)
        #expect(before != nil && before == FileFingerprint(url))
        try Data("x".utf8).write(to: url)
        #expect(FileFingerprint(url) != before)
    }
}
