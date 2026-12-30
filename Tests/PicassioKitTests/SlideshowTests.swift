import Foundation
import Testing
@testable import PicassioKit

@MainActor @Suite struct SlideshowTests {
    /// A clock the test moves by hand.
    @MainActor final class Clock {
        var action: (@MainActor () -> Void)?
        var delay: TimeInterval?
        func fire() { let a = action; action = nil; delay = nil; a?() }
        var scheduler: Slideshow.Scheduler {
            { [self] delay, action in
                MainActor.assumeIsolated { self.delay = delay; self.action = action }
                return { MainActor.assumeIsolated { self.action = nil; self.delay = nil } }
            }
        }
    }

    @Test func staysPausedUntilPlayed() {
        let clock = Clock()
        let show = Slideshow(interval: 3, schedule: clock.scheduler)
        show.photoShown()
        #expect(!show.isPlaying && clock.action == nil)
        show.play()
        #expect(show.isPlaying && clock.delay == 3)
    }

    @Test func countsDownOnlyOnceThePhotoIsShown() {
        let clock = Clock()
        let show = Slideshow(schedule: clock.scheduler)
        var advances = 0
        show.onAdvance = { advances += 1; show.photoChanging() }
        show.play()
        clock.fire()
        #expect(advances == 1 && clock.action == nil)
        show.photoShown()
        #expect(clock.action != nil)
    }

    @Test func playingDuringALoadWaitsForThePhoto() {
        let clock = Clock()
        let show = Slideshow(schedule: clock.scheduler)
        show.photoChanging()
        show.play()
        #expect(show.isPlaying && clock.action == nil)
        show.photoShown()
        #expect(clock.action != nil)
    }

    @Test func playingOnABrokenPhotoMovesOn() {
        let clock = Clock()
        let show = Slideshow(schedule: clock.scheduler)
        show.photoChanging()
        show.photoFailed(outOf: 3)
        show.play()
        #expect(clock.action != nil)
    }

    @Test func arrowKeysRestartTheCountdown() {
        let clock = Clock()
        let show = Slideshow(schedule: clock.scheduler)
        show.play()
        show.photoChanging()
        #expect(clock.action == nil && show.isPlaying)
        show.photoShown()
        #expect(clock.action != nil)
    }

    @Test func pauseStopsAndIntervalChangesApplyAtOnce() {
        let clock = Clock()
        let show = Slideshow(interval: 3, schedule: clock.scheduler)
        show.play()
        show.interval = 8
        #expect(clock.delay == 8)
        show.pause()
        #expect(clock.action == nil && !show.isPlaying)
    }

    @Test func skipsBrokenPhotosButStopsWhenAllAreBroken() {
        let clock = Clock()
        let show = Slideshow(schedule: clock.scheduler)
        var advances = 0
        show.onAdvance = { advances += 1; show.photoFailed(outOf: 4) }
        show.play()
        clock.fire()
        #expect(advances == 4)
        #expect(!show.isPlaying)
    }
}
