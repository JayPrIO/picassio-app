import CoreGraphics
import Foundation

/// One-click improvement. It only moves the sliders, so the user can see what
/// it did and adjust from there.
public enum AutoFix {
    public static func adjustments(for image: CGImage) -> Adjustments {
        var result = Adjustments()
        guard let levels = luminance(of: image) else { return result }
        let dark = percentile(0.01, levels), middle = percentile(0.5, levels), bright = percentile(0.99, levels)
        guard bright > 0.02, bright - dark > 0.02 else { return result }

        // Bring the brightest areas close to white.
        let stops = log2(linear(0.96) / linear(bright))
        result.exposure = rounded(min(max(stops, -0.4), 1.3))

        let gain = pow(2, result.exposure)
        let newDark = encoded(linear(dark) * gain), newMiddle = encoded(linear(middle) * gain)
        // Open up dark photos, and add depth to flat ones.
        if newMiddle < 0.42 { result.shadows = rounded(min((0.42 - newMiddle) * 1.8, 0.6)) }
        if newDark > 0.06 { result.contrast = rounded(min((newDark - 0.06) * 2, 0.5)) }
        result.saturation = 0.08
        return result
    }

    private static func luminance(of image: CGImage) -> [Int]? {
        let width = 160, height = max(1, 160 * image.height / max(1, image.width))
        guard height < 4000, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var histogram = [Int](repeating: 0, count: 256)
        for i in stride(from: 0, to: width * height * 4, by: 4) {
            let y = 0.2126 * Double(bytes[i]) + 0.7152 * Double(bytes[i + 1]) + 0.0722 * Double(bytes[i + 2])
            histogram[min(255, Int(y.rounded()))] += 1
        }
        return histogram
    }

    private static func percentile(_ fraction: Double, _ histogram: [Int]) -> Double {
        let target = Double(histogram.reduce(0, +)) * fraction
        var seen = 0.0
        for (level, count) in histogram.enumerated() {
            seen += Double(count)
            if seen >= target { return Double(level) / 255 }
        }
        return 1
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func encoded(_ v: Double) -> Double {
        min(1, v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055)
    }
    private static func rounded(_ v: Double) -> Double { (v * 100).rounded() / 100 }
}
