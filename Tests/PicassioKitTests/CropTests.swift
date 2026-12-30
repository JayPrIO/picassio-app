import CoreGraphics
import Testing
@testable import PicassioKit

@Suite struct CropTests {
    private let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    @Test func movingStaysInside() {
        let r = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5)
        #expect(CropGeometry.move(r, by: CGPoint(x: 5, y: -5)) == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
    }

    @Test func freeResizeMovesOnlyTheDraggedSides() {
        let r = CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6)
        let out = CropGeometry.resize(r, handle: .init(x: 1, y: 0), to: CGPoint(x: 0.5, y: 0.9), shape: nil)
        #expect(abs(out.minX - 0.2) < 1e-9 && abs(out.maxX - 0.5) < 1e-9 && out.minY == 0.2 && abs(out.height - 0.6) < 1e-9)
        let crossed = CropGeometry.resize(r, handle: .init(x: -1, y: -1), to: CGPoint(x: 2, y: 2), shape: nil)
        #expect(crossed.width >= CropGeometry.smallest - 1e-9 && crossed.height >= CropGeometry.smallest - 1e-9)
    }

    @Test func lockedShapesHoldForEveryHandleAndDrag() {
        let start = CropGeometry.fit(CGRect(x: 0.3, y: 0.25, width: 0.4, height: 0.5), shape: 1.5)
        for shape in [0.4, 1.0, 1.5, 3.0] {
            let r = CropGeometry.fit(start, shape: shape)
            for handle in CropGeometry.Handle.all {
                for x in stride(from: -0.2, through: 1.2, by: 0.2) {
                    for y in stride(from: -0.2, through: 1.2, by: 0.2) {
                        let out = CropGeometry.resize(r, handle: handle, to: CGPoint(x: x, y: y), shape: shape)
                        #expect(abs(out.width / out.height - shape) < 1e-6)
                        #expect(unit.insetBy(dx: -1e-6, dy: -1e-6).contains(out))
                        #expect(out.width > 0.005)
                    }
                }
            }
        }
    }

    @Test func fittingAShapeStaysInside() {
        for shape in [0.2, 0.5, 1, 2, 5] as [CGFloat] {
            let out = CropGeometry.fit(unit, shape: shape)
            #expect(abs(out.width / out.height - shape) < 1e-6)
            #expect(unit.insetBy(dx: -1e-6, dy: -1e-6).contains(out))
            #expect(abs(max(out.width, out.height) - 1) < 1e-6)
        }
    }
}
