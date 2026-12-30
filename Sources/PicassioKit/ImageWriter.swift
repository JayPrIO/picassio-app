import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The formats Picassio writes.
public enum PhotoFormat: String, CaseIterable, Identifiable, Sendable {
    case jpeg, png, heic, avif, tiff

    public var id: String { rawValue }

    public var type: UTType {
        switch self {
        case .jpeg: .jpeg
        case .png: .png
        case .heic: .heic
        case .avif: UTType("public.avif") ?? UTType(importedAs: "public.avif")
        case .tiff: .tiff
        }
    }

    public var name: String { self == .tiff ? "TIFF" : rawValue.uppercased() }
    public var fileExtension: String { self == .jpeg ? "jpg" : rawValue }
    public var hasQuality: Bool { self != .png && self != .tiff }
    var keepsTransparency: Bool { self != .jpeg }
    var isDeep: Bool { self != .jpeg }

    /// The formats this Mac can write.
    public static let available: [PhotoFormat] = {
        let writable = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        return allCases.filter { writable.contains($0.type.identifier) }
    }()
}

/// Whether Save can replace a file, or has to ask for a new one.
public enum SaveRoute: Equatable, Sendable {
    case inPlace(PhotoFormat)
    /// Why not, as a full sentence.
    case saveAs(reason: String)
}

public enum ImageWriter {
    public static let saveQuality = 0.92

    // MARK: Save

    public static func route(for url: URL) -> SaveRoute {
        guard let file = try? PhotoFile(url) else {
            return .saveAs(reason: "This file can’t be read.")
        }
        if file.isRaw {
            return .saveAs(reason: "RAW files are never changed. Save the edited photo as a new file.")
        }
        guard let format = PhotoFormat.available.first(where: { $0.type == file.type }) else {
            let name = file.type.localizedDescription ?? url.pathExtension.uppercased()
            return .saveAs(reason: "Picassio can’t write this file type (\(name)). Save the edited photo as a new file.")
        }
        if CGImageSourceGetCount(file.source) > 1 {
            return .saveAs(reason: "This file holds several images, and saving would keep only one. Save the edited photo as a new file.")
        }
        return .inPlace(format)
    }

    /// Replaces the photo with its edited version. The original stays intact
    /// until the new file is complete.
    public static func save(_ url: URL, recipe: EditRecipe) throws {
        guard case .inPlace(let format) = route(for: url) else {
            throw PhotoError.notWritable(url.lastPathComponent)
        }
        let target = url.resolvingSymlinksInPath()
        let values = try? target.resourceValues(forKeys: [.isUserImmutableKey])
        guard FileManager.default.isWritableFile(atPath: target.path), values?.isUserImmutable != true else {
            throw PhotoError.notWritable(url.lastPathComponent)
        }
        try withTemporaryFile(for: target, named: target.lastPathComponent) { temporary in
            let turned = recipe.isOrientationOnly
                && losslesslyTurn(target, format: format, by: recipe.orientation, to: temporary)
            if !turned {
                try encode(target, recipe: recipe, format: format, quality: saveQuality, maxDimension: nil, to: temporary)
            }
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temporary)
        }
    }

    /// Writes the edited photo to a place the user picked, replacing what is there.
    public static func save(_ url: URL, recipe: EditRecipe, as format: PhotoFormat, to destination: URL) throws {
        try withTemporaryFile(for: destination, named: destination.lastPathComponent) { temporary in
            try encode(url, recipe: recipe, format: format, quality: saveQuality, maxDimension: nil, to: temporary)
            if FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
            } else {
                try FileManager.default.moveItem(at: temporary, to: destination)
            }
        }
    }

    // MARK: Export

    public struct ExportOptions: Equatable, Sendable {
        public var format = PhotoFormat.jpeg
        public var quality = 0.9
        /// Longest side in pixels. Nil keeps the full size; photos never grow.
        public var maxDimension: Int?
        public init() {}
    }

    /// Writes a converted copy into a folder under a name nothing else uses.
    @discardableResult
    public static func export(_ url: URL, recipe: EditRecipe, options: ExportOptions, to folder: URL) throws -> URL {
        let base = url.deletingPathExtension().lastPathComponent
        let ext = options.format.fileExtension
        return try withTemporaryFile(for: folder, named: "export.\(ext)") { temporary in
            try encode(url, recipe: recipe, format: options.format, quality: options.quality,
                       maxDimension: options.maxDimension, to: temporary)
            var number = 1
            while true {
                let name = number == 1 ? "\(base).\(ext)" : "\(base) \(number).\(ext)"
                let destination = folder.appendingPathComponent(name)
                do {
                    // Fails if the name is taken, even if it was taken just now.
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    return destination
                } catch CocoaError.fileWriteFileExists {
                    number += 1
                }
            }
        }
    }

    // MARK: Encoding

    private static func encode(
        _ url: URL, recipe: EditRecipe, format: PhotoFormat, quality: Double, maxDimension: Int?, to destination: URL
    ) throws {
        let file = try PhotoFile(url)
        let failure = PhotoError.encodingFailed(format.name)
        let renderer = PhotoRenderer.shared

        var image = EditPipeline.apply(recipe, to: try file.fullImage())
        let longest = max(image.extent.width, image.extent.height)
        if let maxDimension, longest > CGFloat(maxDimension) {
            let factor = CGFloat(maxDimension) / longest
            let size = CGSize(width: max(1, (image.extent.width * factor).rounded()),
                              height: max(1, (image.extent.height * factor).rounded()))
            image = image.clampedToExtent()
                .transformed(by: CGAffineTransform(scaleX: factor, y: factor), highQualityDownsample: true)
                .cropped(to: CGRect(origin: .zero, size: size))
        }

        let transparent = file.hasAlpha && format.keepsTransparency
        if file.hasAlpha && !transparent {
            image = image.composited(over: CIImage(color: .white).cropped(to: image.extent))
        }

        let deep = format.isDeep && (file.isRaw || file.bitDepth > 8)
        guard let rendered = renderer.render(image, deep: deep, colorSpace: outputColorSpace(file)),
              let final = transparent ? rendered : droppingAlpha(rendered),
              let output = CGImageDestinationCreateWithURL(destination as CFURL, format.type.identifier as CFString, 1, nil)
        else { throw failure }

        CGImageDestinationAddImageAndMetadata(
            output, final, metadata(file, size: CGSize(width: final.width, height: final.height)),
            options(file, format: format, quality: quality) as CFDictionary
        )
        // A resized export is for sharing, so it goes without the HDR layer.
        if maxDimension == nil, format == .heic || format == .jpeg, let gainMap = gainMap(file, recipe: recipe) {
            CGImageDestinationAddAuxiliaryDataInfo(output, kCGImageAuxiliaryDataTypeHDRGainMap, gainMap)
        }
        guard CGImageDestinationFinalize(output),
              let check = CGImageSourceCreateWithURL(destination as CFURL, nil),
              CGImageSourceGetStatus(check) == .statusComplete
        else { throw failure }
    }

    /// Changes only the orientation tag, so the picture isn't compressed again.
    private static func losslesslyTurn(
        _ url: URL, format: PhotoFormat, by turn: PhotoOrientation, to destination: URL
    ) -> Bool {
        guard format == .jpeg || format == .heic, let file = try? PhotoFile(url),
              let output = CGImageDestinationCreateWithURL(destination as CFURL, format.type.identifier as CFString, 1, nil)
        else { return false }
        let total = turn.after(PhotoOrientation(exif: file.orientation)).exif.rawValue
        let options = [kCGImageDestinationOrientation: total] as CFDictionary
        guard CGImageDestinationCopyImageSource(output, file.source, options, nil),
              let check = try? PhotoFile(destination)
        else {
            try? FileManager.default.removeItem(at: destination)
            return false
        }
        return check.orientation.rawValue == total
    }

    private static func outputColorSpace(_ file: PhotoFile) -> CGColorSpace {
        if file.isRaw { return PhotoRenderer.displayP3 }
        let source = CGImageSourceCreateImageAtIndex(file.source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)?.colorSpace
        if let source, source.model == .rgb, source.supportsOutput { return source }
        return CGColorSpace(name: CGColorSpace.sRGB)!
    }

    /// Reinterprets opaque pixels so the file isn't given a needless alpha channel.
    private static func droppingAlpha(_ image: CGImage) -> CGImage? {
        guard let provider = image.dataProvider, let space = image.colorSpace else { return nil }
        let info = image.bitmapInfo.rawValue & ~CGBitmapInfo.alphaInfoMask.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        return CGImage(
            width: image.width, height: image.height, bitsPerComponent: image.bitsPerComponent,
            bitsPerPixel: image.bitsPerPixel, bytesPerRow: image.bytesPerRow, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    /// Metadata that holds a picture: Adobe's preview, and the original and the
    /// depth map that some Android cameras add. They would still show what an
    /// edit removed, such as the part outside a crop.
    private static let hiddenPictures: Set<[String]> = [
        ["http://ns.adobe.com/xap/1.0/", "Thumbnails"],
        ["http://ns.google.com/photos/1.0/image/", "Data"],
        ["http://ns.google.com/photos/1.0/depthmap/", "Data"],
    ]

    /// Camera, location, caption and rating data. The pixels are now upright,
    /// so the orientation tag goes back to normal.
    private static func metadata(_ file: PhotoFile, size: CGSize) -> CGImageMetadata? {
        let original = CGImageSourceCopyMetadataAtIndex(file.source, 0, nil)
        guard let copy = original.flatMap(CGImageMetadataCreateMutableCopy) else { return nil }
        CGImageMetadataSetValueMatchingImageProperty(copy, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, 1 as CFNumber)
        for (key, value) in [(kCGImagePropertyExifPixelXDimension, size.width), (kCGImagePropertyExifPixelYDimension, size.height)] {
            CGImageMetadataSetValueMatchingImageProperty(copy, kCGImagePropertyExifDictionary, key, Int(value) as CFNumber)
        }
        for tag in CGImageMetadataCopyTags(copy) as? [CGImageMetadataTag] ?? [] {
            guard let space = CGImageMetadataTagCopyNamespace(tag) as String?,
                  let prefix = CGImageMetadataTagCopyPrefix(tag) as String?,
                  let name = CGImageMetadataTagCopyName(tag) as String?,
                  hiddenPictures.contains([space, name])
            else { continue }
            CGImageMetadataRemoveTagWithPath(copy, nil, "\(prefix):\(name)" as CFString)
        }
        return copy
    }

    private static func options(_ file: PhotoFile, format: PhotoFormat, quality: Double) -> [CFString: Any] {
        var options: [CFString: Any] = [kCGImagePropertyOrientation: 1]
        if format.hasQuality { options[kCGImageDestinationLossyCompressionQuality] = quality }
        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight, kCGImagePropertyMakerAppleDictionary] {
            options[key] = file.properties[key]
        }
        return options
    }

    struct GainMapLayout: Equatable {
        let width: Int, height: Int, rowBytes: Int

        /// Nil unless every row really is inside the data. The numbers come from
        /// the file, and Core Image reads as far as they say.
        init?(_ description: [String: Any], byteCount: Int) {
            let gray8 = 0x4C30_3038 // 'L008'
            guard description["PixelFormat"] as? Int == gray8,
                  let width = description["Width"] as? Int, width > 0,
                  let height = description["Height"] as? Int, height > 0,
                  let rowBytes = description["BytesPerRow"] as? Int, rowBytes >= width
            else { return nil }
            let (needed, overflow) = rowBytes.multipliedReportingOverflow(by: height)
            guard !overflow, needed <= byteCount else { return nil }
            (self.width, self.height, self.rowBytes) = (width, height, rowBytes)
        }
    }

    /// The HDR layer of iPhone photos, turned and cropped like the photo itself.
    private static func gainMap(_ file: PhotoFile, recipe: EditRecipe) -> CFDictionary? {
        guard var info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(file.source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any],
              let data = info[kCGImageAuxiliaryDataInfoData] as? Data,
              var description = info[kCGImageAuxiliaryDataInfoDataDescription] as? [String: Any],
              let layout = GainMapLayout(description, byteCount: data.count)
        else { return nil }

        let source = CIImage(bitmapData: data, bytesPerRow: layout.rowBytes, size: CGSize(width: layout.width, height: layout.height),
                             format: .L8, colorSpace: nil)
        let edited = EditPipeline.geometry(recipe, source.oriented(file.orientation))
        let (newWidth, newHeight) = (Int(edited.extent.width), Int(edited.extent.height))
        // Whole multiples of 16 keep Core Image's row alignment happy.
        let newRowBytes = (newWidth + 15) / 16 * 16
        var pixels = Data(count: newRowBytes * newHeight)
        pixels.withUnsafeMutableBytes { buffer in
            guard let start = buffer.baseAddress else { return }
            PhotoRenderer.shared.context.render(edited, toBitmap: start, rowBytes: newRowBytes,
                                                bounds: edited.extent, format: .L8, colorSpace: nil)
        }
        description["Width"] = newWidth
        description["Height"] = newHeight
        description["BytesPerRow"] = newRowBytes
        info[kCGImageAuxiliaryDataInfoData] = pixels
        info[kCGImageAuxiliaryDataInfoDataDescription] = description
        return info as CFDictionary
    }

    /// Works in a scratch folder on the destination's disk, so the final move is
    /// a swap and never a half-written file.
    private static func withTemporaryFile<T>(for destination: URL, named name: String, _ body: (URL) throws -> T) throws -> T {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination, create: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder.appendingPathComponent(name))
    }
}
