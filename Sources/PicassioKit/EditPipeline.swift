import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

/// Turns a recipe into pixels. The on-screen preview and the saved file both go
/// through here, so what you see is what gets written.
public enum EditPipeline {
    /// - Parameters:
    ///   - image: the photo, already upright according to its metadata.
    ///   - scale: size of `image` relative to the full-resolution photo. Keeps
    ///     sharpening looking the same on a small preview and in the saved file.
    public static func apply(_ recipe: EditRecipe, to image: CIImage, scale: CGFloat = 1) -> CIImage {
        tone(recipe.adjustments, geometry(recipe, image), scale: scale)
    }

    // MARK: Geometry

    public static func geometry(_ recipe: EditRecipe, _ image: CIImage) -> CIImage {
        var result = movedToOrigin(image)
        if recipe.straighten != 0 {
            result = straightened(result, degrees: recipe.straighten)
        }
        if let crop = recipe.crop {
            result = movedToOrigin(result.cropped(to: pixelRect(crop, in: result.extent.size)))
        }
        if recipe.orientation != .identity {
            result = movedToOrigin(result.oriented(recipe.orientation.exif))
        }
        return result
    }

    /// Pixel size of the edited photo, without rendering it.
    public static func outputSize(_ recipe: EditRecipe, source: CGSize) -> CGSize {
        var size = source
        if recipe.straighten != 0 { size = inscribedSize(size, degrees: recipe.straighten) }
        if let crop = recipe.crop { size = pixelRect(crop, in: size).size }
        return recipe.orientation.swapsAxes ? CGSize(width: size.height, height: size.width) : size
    }

    /// Largest upright rectangle of the same shape that fits inside the photo
    /// once it is tilted, so straightening never shows empty corners.
    public static func inscribedSize(_ size: CGSize, degrees: Double) -> CGSize {
        let angle = abs(degrees) * .pi / 180
        let (s, c) = (sin(angle), cos(angle))
        let fit = min(size.width / (size.width * c + size.height * s),
                      size.height / (size.width * s + size.height * c))
        return CGSize(width: max(1, (size.width * fit).rounded(.down)),
                      height: max(1, (size.height * fit).rounded(.down)))
    }

    private static func straightened(_ image: CIImage, degrees: Double) -> CIImage {
        let size = image.extent.size
        let target = inscribedSize(size, degrees: degrees)
        // Core Image's y axis points up, so clockwise is negative.
        let transform = CGAffineTransform(translationX: target.width / 2, y: target.height / 2)
            .rotated(by: -degrees * .pi / 180)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
        return image.clampedToExtent().transformed(by: transform).cropped(to: CGRect(origin: .zero, size: target))
    }

    /// Converts a unit rectangle (y down) to whole pixels (y up).
    private static func pixelRect(_ unit: CGRect, in size: CGSize) -> CGRect {
        let left = (unit.minX * size.width).rounded()
        let right = (unit.maxX * size.width).rounded()
        let top = (unit.minY * size.height).rounded()
        let bottom = (unit.maxY * size.height).rounded()
        let width = min(max(1, right - left), size.width)
        let height = min(max(1, bottom - top), size.height)
        let x = min(max(0, left), size.width - width)
        let y = min(max(0, top), size.height - height)
        return CGRect(x: x, y: size.height - y - height, width: width, height: height)
    }

    private static func movedToOrigin(_ image: CIImage) -> CIImage {
        let origin = image.extent.origin
        guard origin != .zero else { return image }
        return image.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    // MARK: Tone and color

    public static func tone(_ a: Adjustments, _ image: CIImage, scale: CGFloat) -> CIImage {
        guard a != Adjustments() else { return image }
        let extent = image.extent
        var result = image

        if a.exposure != 0 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = result
            filter.ev = Float(a.exposure)
            result = filter.outputImage ?? result
        }
        if a.temperature != 0 || a.tint != 0 {
            // "This light was neutral": naming a bluer light warms the photo.
            let filter = CIFilter.temperatureAndTint()
            filter.inputImage = result
            let mired = 1_000_000 / 6500 - a.temperature * 55
            filter.neutral = CIVector(x: 1_000_000 / mired, y: a.tint * 60)
            filter.targetNeutral = CIVector(x: 6500, y: 0)
            result = filter.outputImage ?? result
        }
        if a.brightness != 0 {
            // A gamma change moves the midtones and leaves black and white alone.
            let filter = CIFilter.gammaAdjust()
            filter.inputImage = result
            filter.power = Float(pow(2, -a.brightness))
            result = filter.outputImage ?? result
        }
        if a.contrast != 0 || a.highlights != 0 || a.shadows != 0 {
            let fade = max(0, -a.contrast) * 0.12
            let low = min(max(0.25 + a.shadows * 0.12 - a.contrast * 0.10, fade + 0.03), 0.47)
            let high = max(min(0.75 + a.highlights * 0.12 + a.contrast * 0.10, 0.97 - fade), 0.53)
            let filter = CIFilter.toneCurve()
            filter.inputImage = result
            filter.point0 = CGPoint(x: 0, y: fade)
            filter.point1 = CGPoint(x: 0.25, y: low)
            filter.point2 = CGPoint(x: 0.5, y: 0.5)
            filter.point3 = CGPoint(x: 0.75, y: high)
            filter.point4 = CGPoint(x: 1, y: 1 - fade)
            result = filter.outputImage ?? result
        }
        if a.saturation != 0 {
            let filter = CIFilter.colorControls()
            filter.inputImage = result
            filter.saturation = Float(1 + a.saturation)
            filter.brightness = 0
            filter.contrast = 1
            result = filter.outputImage ?? result
        }
        if a.sharpness > 0 {
            let filter = CIFilter.unsharpMask()
            filter.inputImage = result.clampedToExtent()
            filter.radius = Float(2.5 * scale)
            filter.intensity = Float(a.sharpness * 1.2)
            result = filter.outputImage ?? result
        }
        return result.cropped(to: extent)
    }
}
