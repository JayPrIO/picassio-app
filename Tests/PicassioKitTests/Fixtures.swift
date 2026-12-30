import CoreGraphics
import CoreImage
import Foundation
import ImageIO
@testable import PicassioKit

/// A folder that lives as long as the test does.
final class TestFolder {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("picassio-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func file(_ name: String) -> URL { url.appendingPathComponent(name) }
    @discardableResult func touch(_ name: String) throws -> URL {
        try Data().write(to: file(name)); return file(name)
    }
    var names: [String] { (try? FileManager.default.contentsOfDirectory(atPath: url.path).sorted()) ?? [] }
}

enum Corner: String, CaseIterable { case red, green, blue, yellow }

enum Fixture {
    static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Top-left red, top-right green, bottom-left blue, bottom-right yellow.
    static func corners(width: Int = 240, height: Int = 160, space: CGColorSpace = sRGB, deep: Bool = false) -> CGImage {
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | (deep ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: deep ? 16 : 8, bytesPerRow: 0, space: space, bitmapInfo: info)!
        let (w, h) = (Double(width) / 2, Double(height) / 2)
        let quadrants: [(Double, Double, [CGFloat])] = [(0.0, h, [0.8, 0.1, 0.1]), (w, h, [0.1, 0.7, 0.1]), (0, 0, [0.1, 0.1, 0.8]), (w, 0, [0.8, 0.8, 0.1])]
        for (x, y, rgb) in quadrants {
            c.setFillColor(CGColor(colorSpace: space, components: rgb + [1])!)
            c.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        return c.makeImage()!
    }

    static func grey(_ level: Double, size: Int = 64) -> CGImage {
        let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(CGColor(colorSpace: sRGB, components: [level, level, level, 1])!)
        c.fill(CGRect(x: 0, y: 0, width: size, height: size))
        return c.makeImage()!
    }

    /// Left half see-through, right half red.
    static func halfTransparent() -> CGImage {
        let c = CGContext(data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(colorSpace: sRGB, components: [0.8, 0.1, 0.1, 1])!)
        c.fill(CGRect(x: 50, y: 0, width: 50, height: 60))
        return c.makeImage()!
    }

    static func write(_ images: [CGImage], type: String, to url: URL, properties: [CFString: Any] = [:], gainMap: CFDictionary? = nil) {
        let output = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, images.count, nil)!
        var all = properties
        all[kCGImageDestinationLossyCompressionQuality] = 0.95
        for image in images { CGImageDestinationAddImage(output, image, all as CFDictionary) }
        if let gainMap { CGImageDestinationAddAuxiliaryDataInfo(output, kCGImageAuxiliaryDataTypeHDRGainMap, gainMap) }
        precondition(CGImageDestinationFinalize(output))
    }

    static var cameraData: [CFString: Any] { [
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "Test 35mm", kCGImagePropertyExifISOSpeedRatings: [400]] as [CFString: Any],
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 12.5, kCGImagePropertyGPSLatitudeRef: "N"] as [CFString: Any],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "TestCam"] as [CFString: Any],
    ] }
}

/// Reads colours back in sRGB at unit positions (origin top-left).
struct Pixels {
    let width: Int, height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width; height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes {
            let c = CGContext(data: $0.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: Fixture.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        bytes = data
    }

    /// The photo as any app would show it, orientation tag applied.
    init(file url: URL) throws { self.init(try PhotoFile(url).preview(maxPixel: 4000).image) }

    func at(_ x: Double, _ y: Double) -> [Double] {
        let i = (min(height - 1, Int(y * Double(height))) * width + min(width - 1, Int(x * Double(width)))) * 4
        return (0..<4).map { Double(bytes[i + $0]) / 255 }
    }

    func corner(_ x: Double, _ y: Double) -> Corner {
        let c = at(x, y)
        return switch (c[0] > 0.45, c[1] > 0.45, c[2] > 0.45) {
        case (true, false, false): .red
        case (false, true, false): .green
        case (false, false, true): .blue
        default: .yellow
        }
    }

    /// Top-left, top-right, bottom-left, bottom-right.
    var corners: [Corner] { [corner(0.2, 0.2), corner(0.8, 0.2), corner(0.2, 0.8), corner(0.8, 0.8)] }

    func difference(from other: Pixels) -> Double {
        guard width == other.width, height == other.height else { return 1 }
        return zip(bytes, other.bytes).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(bytes.count) / 255
    }
}
