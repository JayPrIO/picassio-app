import CoreGraphics
import CoreImage
import Testing
@testable import PicassioKit

@Suite struct EditTests {
    func render(_ recipe: EditRecipe, _ image: CGImage = Fixture.corners()) -> Pixels {
        let edited = EditPipeline.apply(recipe, to: CIImage(cgImage: image))
        return Pixels(PhotoRenderer.shared.render(edited, colorSpace: Fixture.sRGB)!)
    }

    @Test func rotationAndFlipsMoveTheRightCorners() {
        var r = EditRecipe()
        #expect(render(r).corners == [.red, .green, .blue, .yellow])
        r.orientation.rotateClockwise()
        let turned = render(r)
        #expect(turned.corners == [.blue, .red, .yellow, .green])
        #expect(turned.width == 160 && turned.height == 240)
        r = EditRecipe(); r.orientation.rotateCounterclockwise()
        #expect(render(r).corners == [.green, .yellow, .red, .blue])
        r = EditRecipe(); r.orientation.flipHorizontal()
        #expect(render(r).corners == [.green, .red, .yellow, .blue])
        r = EditRecipe(); r.orientation.flipVertical()
        #expect(render(r).corners == [.blue, .yellow, .red, .green])
    }

    @Test func pointMappingAgreesWithPixels() {
        let base = render(EditRecipe())
        for o in PhotoOrientation.all {
            var r = EditRecipe(); r.orientation = o
            let pixels = render(r)
            for p in [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.2), CGPoint(x: 0.2, y: 0.8)] {
                let q = o.apply(to: p)
                #expect(pixels.corner(q.x, q.y) == base.corner(p.x, p.y))
            }
        }
    }

    @Test func croppingWhatIsSeenWorksInEveryOrientation() {
        for o in PhotoOrientation.all {
            var r = EditRecipe(); r.orientation = o
            let whole = render(r)
            r.displayedCrop = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
            let cropped = render(r)
            #expect(cropped.width == whole.width / 2 && cropped.height == whole.height / 2)
            #expect(Set(cropped.corners) == [whole.corner(0.2, 0.2)])
        }
    }

    @Test func rotatingAfterACropKeepsTheSameArea() {
        var r = EditRecipe()
        r.displayedCrop = CGRect(x: 0, y: 0, width: 1, height: 0.5)
        #expect(render(r).corners == [.red, .green, .red, .green])
        r.orientation.rotateClockwise()
        let turned = render(r)
        #expect(turned.corners == [.red, .red, .green, .green])
        #expect(turned.width == 80 && turned.height == 240)
    }

    @Test func predictedSizeMatchesRenderedSize() {
        for degrees in [0.0, 7, -31.5] {
            for crop in [nil, CGRect(x: 0.13, y: 0.27, width: 0.41, height: 0.33)] {
                var r = EditRecipe()
                r.straighten = degrees; r.crop = crop; r.orientation.rotateClockwise()
                let size = EditPipeline.outputSize(r, source: CGSize(width: 240, height: 160))
                let pixels = render(r)
                #expect(CGSize(width: pixels.width, height: pixels.height) == size)
            }
        }
    }

    @Test func straighteningTurnsClockwiseWithoutEmptyCorners() {
        var r = EditRecipe(); r.straighten = 20
        let pixels = render(r)
        for (x, y) in [(0.01, 0.01), (0.99, 0.01), (0.01, 0.99), (0.99, 0.99)] { #expect(pixels.at(x, y)[3] > 0.99) }
        // Clockwise: red (top-left) spreads right along the top edge.
        #expect(pixels.corner(0.55, 0.03) == .red)
        #expect(pixels.corner(0.45, 0.97) == .yellow)
    }

    @Test func slidersMoveInTheExpectedDirection() {
        func level(_ grey: Double, _ change: (inout Adjustments) -> Void) -> [Double] {
            var r = EditRecipe(); change(&r.adjustments)
            return render(r, Fixture.grey(grey)).at(0.5, 0.5)
        }
        #expect(level(0.5) { $0.exposure = 1 }[0] > 0.6)
        #expect(level(0.5) { $0.exposure = -1 }[0] < 0.4)
        #expect(level(0.5) { $0.brightness = 0.5 }[0] > 0.55)
        #expect(level(0.5) { $0.brightness = -0.5 }[0] < 0.45)
        #expect(level(0.25) { $0.shadows = 1 }[0] > 0.3)
        #expect(level(0.25) { $0.shadows = -1 }[0] < 0.2)
        #expect(level(0.75) { $0.highlights = 1 }[0] > 0.8)
        #expect(level(0.75) { $0.highlights = -1 }[0] < 0.7)
        #expect(level(0.25) { $0.contrast = 1 }[0] < 0.2)
        #expect(level(0.75) { $0.contrast = 1 }[0] > 0.8)
        #expect(level(0.25) { $0.contrast = -1 }[0] > 0.3)
        let warm = level(0.5) { $0.temperature = 1 }, cool = level(0.5) { $0.temperature = -1 }
        #expect(warm[0] > warm[2] + 0.05)
        #expect(cool[2] > cool[0] + 0.05)
        let magenta = level(0.5) { $0.tint = 1 }, green = level(0.5) { $0.tint = -1 }
        #expect(magenta[1] < magenta[0] - 0.02)
        #expect(green[1] > green[0] + 0.02)
    }

    @Test func blackAndWhiteStayPut() {
        for change: (inout Adjustments) -> Void in [{ $0.brightness = 1 }, { $0.shadows = 1; $0.highlights = 1 }, { $0.contrast = 1 }] {
            var r = EditRecipe(); change(&r.adjustments)
            #expect(render(r, Fixture.grey(0)).at(0.5, 0.5)[0] < 0.02)
            #expect(render(r, Fixture.grey(1)).at(0.5, 0.5)[0] > 0.98)
        }
    }

    @Test func fullDesaturationIsGrey() {
        var r = EditRecipe(); r.adjustments.saturation = -1
        let c = render(r).at(0.2, 0.2)
        #expect(abs(c[0] - c[1]) < 0.02 && abs(c[1] - c[2]) < 0.02)
    }

    @Test func sharpeningLooksTheSameAtPreviewSize() {
        // Blur a hard edge, then compare full size against a half-size preview.
        let big = CIImage(cgImage: Fixture.corners(width: 800, height: 600))
        var r = EditRecipe(); r.adjustments.sharpness = 1
        let half = CGAffineTransform(scaleX: 0.5, y: 0.5)
        let full = EditPipeline.apply(r, to: big).transformed(by: half, highQualityDownsample: true)
        let preview = EditPipeline.apply(r, to: big.transformed(by: half, highQualityDownsample: true), scale: 0.5)
        let box = CGRect(x: 0, y: 0, width: 400, height: 300)
        let a = Pixels(PhotoRenderer.shared.render(full, rect: box, colorSpace: Fixture.sRGB)!)
        let b = Pixels(PhotoRenderer.shared.render(preview, rect: box, colorSpace: Fixture.sRGB)!)
        #expect(a.difference(from: b) < 0.01)
    }

    @Test func historyGroupsSliderDragsAndTracksUnsavedEdits() {
        var h = EditHistory()
        func with(_ change: (inout EditRecipe) -> Void) -> EditRecipe { var r = h.current; change(&r); return r }
        for v in [0.1, 0.2, 0.3] { h.apply(with { $0.adjustments.exposure = v }, group: "exposure") }
        h.endGroup()
        h.apply(with { $0.adjustments.exposure = 0.5 }, group: "exposure")
        h.apply(with { $0.orientation.rotateClockwise() })
        #expect(h.needsSaving)
        h.undo()
        #expect(h.current.orientation == .identity && h.current.adjustments.exposure == 0.5)
        h.undo()
        #expect(h.current.adjustments.exposure == 0.3)
        h.undo()
        #expect(!h.hasEdits && !h.needsSaving && !h.canUndo)
        h.redo()
        #expect(h.current.adjustments.exposure == 0.3)
        h.markSaved()
        #expect(h.hasEdits && !h.needsSaving)
        h.undo()
        #expect(!h.needsSaving)
    }

    @Test func autoFixBrightensDarkPhotosAndLeavesGoodOnesAlone() {
        func gradient(_ low: Double, _ high: Double) -> CGImage {
            let c = CGContext(data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0, space: Fixture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            for x in 0..<200 {
                let v = low + (high - low) * Double(x) / 199
                c.setFillColor(CGColor(colorSpace: Fixture.sRGB, components: [v, v, v, 1])!)
                c.fill(CGRect(x: x, y: 0, width: 1, height: 100))
            }
            return c.makeImage()!
        }
        let dark = AutoFix.adjustments(for: gradient(0, 0.45))
        #expect(dark.exposure > 0.8)
        let good = AutoFix.adjustments(for: gradient(0, 0.97))
        #expect(abs(good.exposure) < 0.1 && good.contrast == 0 && good.shadows < 0.05)
        #expect(AutoFix.adjustments(for: gradient(0.35, 0.7)).contrast > 0.1)
        #expect(AutoFix.adjustments(for: Fixture.grey(0)) == Adjustments())
    }
}
