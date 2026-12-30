import AppKit
import Testing
@testable import Picassio

/// Draws the interface to image files for a person to look at. Runs only when
/// PICASSIO_SNAPSHOTS (output folder) and PICASSIO_PHOTOS (input folder) are set.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PICASSIO_SNAPSHOTS"] != nil))
struct SnapshotTests {
    @Test func drawEveryState() async throws {
        let v = try Viewer()
        defer { v.close() }
        let photos = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICASSIO_PHOTOS"]!)
        await v.model.open([photos.appendingPathComponent("IMG_3.png")])
        try await v.until("shown") { v.model.stage == .ready && v.model.photos.count > 1 }
        try await Task.sleep(for: .seconds(1))
        try v.snapshot("1-viewer")
        v.press("e")
        v.model.setAdjustment(\.exposure, 0.6)
        v.model.setAdjustment(\.temperature, 0.5)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("2-editing")
        v.press("c")
        v.model.setCropRatio(.square, swapped: false)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("3-crop")
        v.press("\r", code: Viewer.enter)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("4-cropped")
        v.press("e")
        v.model.startExport()
        try await Task.sleep(for: .seconds(0.5))
        try v.snapshot("5-export")
        v.press("", code: Viewer.escape)
        v.press(" ", code: Viewer.space)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("6-slideshow")
        v.press(" ", code: Viewer.space)
        v.press("", code: 119)
        try await v.until("broken photo reported") { if case .failed = v.model.stage { true } else { false } }
        try await Task.sleep(for: .seconds(0.4))
        try v.snapshot("7-broken")
    }

    @Test func drawWindowMode() async throws {
        let v = try Viewer(mode: .window)
        defer { v.close() }
        let photos = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICASSIO_PHOTOS"]!)
        await v.model.open([photos.appendingPathComponent("IMG_5.jpg")])
        try await v.until("shown") { v.model.stage == .ready && v.model.photos.count > 1 }
        for (name, size) in [("w1-default", CGSize(width: 1200, height: 800)), ("w2-smallest", CGSize(width: 720, height: 500))] {
            v.window.setContentSize(size)
            try await Task.sleep(for: .seconds(0.8))
            try v.snapshot(name)
        }
        v.press("e")
        v.model.setAdjustment(\.exposure, 0.5)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("w3-smallest-editing")
        v.window.setContentSize(CGSize(width: 1000, height: 640))
        v.press("c")
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("w4-crop")
        v.press("", code: Viewer.escape)
        v.press(" ", code: Viewer.space)
        try await Task.sleep(for: .seconds(0.7))
        try v.snapshot("w5-slideshow")
    }
}
