import CoreGraphics
import Testing
@testable import PicassioKit

@Suite struct OrientationTests {
    @Test func fourTurnsOrTwoFlipsReturnToStart() {
        for start in PhotoOrientation.all {
            var o = start
            for _ in 0..<4 { o.rotateClockwise() }
            #expect(o == start)
            o.flipHorizontal(); o.flipHorizontal()
            #expect(o == start)
            o.flipVertical(); o.flipVertical()
            #expect(o == start)
            o.rotateClockwise(); o.rotateCounterclockwise()
            #expect(o == start)
        }
    }

    @Test func inverseUndoes() {
        for o in PhotoOrientation.all {
            #expect(o.inverse.after(o) == .identity)
            #expect(PhotoOrientation(exif: o.exif) == o)
        }
    }

    @Test func composingMatchesApplyingInTurn() {
        let p = CGPoint(x: 0.2, y: 0.35)
        for a in PhotoOrientation.all {
            for b in PhotoOrientation.all {
                let together = b.after(a).apply(to: p)
                let inTurn = b.apply(to: a.apply(to: p))
                #expect(abs(together.x - inTurn.x) < 1e-9 && abs(together.y - inTurn.y) < 1e-9)
            }
        }
    }
}
