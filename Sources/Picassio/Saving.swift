import Foundation
import Observation
import PicassioKit
import UniformTypeIdentifiers

extension ViewerModel {
    /// Saves the current photo. Returns false if the user backed out or it failed.
    @discardableResult
    func save() async -> Bool {
        applyCrop()
        guard let url = current, history.hasEdits else { return false }
        return await save(url)
    }

    func save(_ url: URL) async -> Bool {
        guard !isSaving, let recipe = histories[url]?.current else { return false }
        beginSaving()
        let route = try? await fileQueue.run { ImageWriter.route(for: url) }
        endSaving()

        switch route {
        case .saveAs(let reason): return await saveAs(url, reason: reason)
        case nil: return false
        case .inPlace: break
        }

        if let before = fingerprintBeforeEditing(url), before != FileFingerprint(url) {
            let replace = await prompter.ask(
                "“\(url.lastPathComponent)” was changed by another app",
                "Saving now replaces those changes with your edited version.",
                buttons: ["Cancel", "Replace"]
            ) == 1
            guard replace else { return false }
        }

        beginSaving()
        defer { endSaving() }
        do {
            try await fileQueue.run { try ImageWriter.save(url, recipe: recipe) }
        } catch PhotoError.notWritable(let name) {
            endSaving()
            return await saveAs(url, reason: "“\(name)” is locked or read-only. Save the edited photo as a new file.")
        } catch {
            await report("“\(url.lastPathComponent)” wasn’t saved", error)
            return false
        }
        editsWereSaved(in: url)
        notify("Saved")
        return true
    }

    @discardableResult
    func saveAs() async -> Bool {
        applyCrop()
        guard let url = current, stage == .ready else { return false }
        return await saveAs(url, reason: nil)
    }

    private func saveAs(_ url: URL, reason: String?) async -> Bool {
        guard !isSaving else { return false }
        slideshow.pause()
        guard let destination = await prompter.saveLocation(for: url, reason: reason) else { return false }

        let format = UTType(filenameExtension: destination.pathExtension)
            .flatMap { type in PhotoFormat.available.first { $0.type == type } } ?? .jpeg
        let recipe = histories[url]?.current ?? EditRecipe()
        beginSaving()
        defer { endSaving() }
        do {
            try await fileQueue.run { try ImageWriter.save(url, recipe: recipe, as: format, to: destination) }
        } catch {
            await report("“\(destination.lastPathComponent)” wasn’t saved", error)
            return false
        }
        editsWereSaved(from: url, as: destination)
        notify("Saved as \(destination.lastPathComponent)")
        return true
    }

    /// Asks about unsaved edits. True means it's fine to close.
    func confirmClosing() async -> Bool {
        let unsaved = unsavedPhotos
        guard !unsaved.isEmpty else { return true }
        let answer: Int
        if unsaved.count == 1 {
            answer = await prompter.ask(
                "Save your edits to “\(unsaved[0].lastPathComponent)”?",
                "If you don’t save, your edits are lost.",
                buttons: ["Save", "Cancel", "Don’t Save"]
            )
        } else {
            let names = unsaved.prefix(6).map(\.lastPathComponent).joined(separator: "\n")
            let more = unsaved.count > 6 ? "\n…and \(unsaved.count - 6) more" : ""
            answer = await prompter.ask(
                "Save your edits to \(unsaved.count) photos?",
                "If you don’t save, your edits are lost.\n\n\(names)\(more)",
                buttons: ["Save All", "Cancel", "Discard All"]
            )
        }
        switch answer {
        case 0:
            for url in unsaved where !(await save(url)) { return false }
            return true
        case 2: return true
        default: return false
        }
    }

    // MARK: Export

    func startExport() {
        guard stage == .ready, export == nil, !isSaving else { return }
        applyCrop()
        slideshow.pause()
        export = ExportJob()
    }

    func runExport() async {
        guard let job = export, !job.isRunning, let current,
              let folder = await prompter.exportFolder(startingAt: current.deletingLastPathComponent())
        else { return }
        await runExport(job, to: folder)
    }

    func runExport(_ job: ExportJob, to folder: URL) async {
        guard let current else { return }
        let urls = job.wholeFolder ? photos : [current]
        let recipes = histories.mapValues(\.current)
        let options = job.options
        job.start(total: urls.count)
        var failures: [String] = []
        for url in urls {
            if job.isCancelled { break }
            do {
                let recipe = recipes[url] ?? EditRecipe()
                try await fileQueue.run { _ = try ImageWriter.export(url, recipe: recipe, options: options, to: folder) }
            } catch {
                failures.append(url.lastPathComponent)
            }
            job.finishedOne()
        }
        let exported = job.done - failures.count
        let cancelled = job.isCancelled
        export = nil
        notify("\(cancelled ? "Stopped. " : "")Exported \(exported) \(exported == 1 ? "photo" : "photos") to “\(folder.lastPathComponent)”")
        if !failures.isEmpty {
            let names = failures.prefix(8).joined(separator: "\n")
            _ = await prompter.ask("\(failures.count) \(failures.count == 1 ? "photo" : "photos") couldn’t be exported",
                          names + (failures.count > 8 ? "\n…and \(failures.count - 8) more" : ""), buttons: ["OK"])
        }
    }

    private func report(_ title: String, _ error: any Error) async {
        _ = await prompter.ask(title, error.localizedDescription, buttons: ["OK"])
    }
}

/// The export panel's choices and progress.
@MainActor @Observable
final class ExportJob {
    var options = ImageWriter.ExportOptions()
    var wholeFolder = false
    private(set) var isRunning = false
    private(set) var isCancelled = false
    private(set) var done = 0
    private(set) var total = 0

    func start(total: Int) { isRunning = true; self.total = total; done = 0 }
    func finishedOne() { done += 1 }
    func cancel() { isCancelled = true }
}
