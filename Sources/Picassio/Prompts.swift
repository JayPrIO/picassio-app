import AppKit
import PicassioKit
import UniformTypeIdentifiers

/// Questions only the user can answer. Tests supply their own answers.
@MainActor
protocol Prompting: AnyObject {
    /// Returns the position of the chosen button, or -1.
    func ask(_ title: String, _ text: String, buttons: [String]) async -> Int
    func saveLocation(for url: URL, reason: String?) async -> URL?
    func exportFolder(startingAt folder: URL) async -> URL?
}

/// Asks with standard macOS sheets.
final class SheetPrompter: Prompting {
    weak var window: NSWindow?

    func ask(_ title: String, _ text: String, buttons: [String]) async -> Int {
        guard let window else { return -1 }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        for button in buttons {
            let added = alert.addButton(withTitle: button)
            if button == "Cancel" { added.keyEquivalent = "\u{1b}" }
            if ["Don’t Save", "Discard All", "Replace"].contains(button) { added.hasDestructiveAction = true }
        }
        let response = await alert.beginSheetModal(for: window)
        return response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }

    func saveLocation(for url: URL, reason: String?) async -> URL? {
        guard let window else { return nil }
        let formats = PhotoFormat.available
        let ownType = UTType(filenameExtension: url.pathExtension)
        let own = formats.first { $0.type == ownType }
        let base = url.deletingPathExtension().lastPathComponent
        let panel = NSSavePanel()
        panel.allowedContentTypes = formats.map(\.type)
        panel.showsContentTypes = true
        panel.currentContentType = (own ?? .jpeg).type
        panel.canCreateDirectories = true
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = own == nil ? base : "\(base) edited"
        if let reason { panel.message = reason }
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }

    func exportFolder(startingAt folder: URL) async -> URL? {
        guard let window else { return nil }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.message = "Choose where to put the exported photos."
        panel.prompt = "Export Here"
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }
}
