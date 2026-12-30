import CoreGraphics
import CoreImage

/// Draws Core Image recipes into bitmaps.
public final class PhotoRenderer: Sendable {
    public static let shared = PhotoRenderer()
    public static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!

    let context = CIContext(options: [
        .workingFormat: CIFormat.RGBAh,
        .cacheIntermediates: false,
    ])

    /// - Parameter rect: the part to draw, in `image` coordinates. All by default.
    public func render(_ image: CIImage, rect: CGRect? = nil, deep: Bool = false, colorSpace: CGColorSpace) -> CGImage? {
        context.createCGImage(image, from: rect ?? image.extent, format: deep ? .RGBA16 : .RGBA8, colorSpace: colorSpace)
    }

    /// Core Image promises an image before it knows it can draw it. Draws one
    /// pixel from the middle to find out.
    func canRender(_ image: CIImage) -> Bool {
        let middle = CGRect(x: image.extent.midX.rounded(.down), y: image.extent.midY.rounded(.down), width: 1, height: 1)
        return render(image, rect: middle, colorSpace: Self.displayP3) != nil
    }

    /// The edited photo at preview size.
    public func render(_ preview: PhotoPreview, recipe: EditRecipe) -> CGImage? {
        if recipe.isIdentity { return preview.image }
        let edited = EditPipeline.apply(recipe, to: CIImage(cgImage: preview.image), scale: preview.scale)
        return render(edited, colorSpace: Self.displayP3)
    }
}
