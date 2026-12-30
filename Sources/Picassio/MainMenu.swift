import AppKit

@MainActor
enum MainMenu {
    static func build() -> NSMenu {
        let main = NSMenu()
        add(to: main, "Picassio", [
            item("About Picassio", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Hide Picassio", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit Picassio", #selector(NSApplication.terminate(_:)), "q"),
        ])
        add(to: main, "File", [
            item("Open…", #selector(AppDelegate.openDocument), "o"),
            .separator(),
            item("Close", #selector(AppDelegate.closeViewer), "w"),
            item("Save", #selector(AppDelegate.saveDocument), "s"),
            item("Save As…", #selector(AppDelegate.saveDocumentAs), "s", [.command, .shift]),
            .separator(),
            item("Export…", #selector(AppDelegate.exportPhotos), "e", [.command, .shift]),
        ])
        add(to: main, "Edit", [
            item("Undo", #selector(AppDelegate.undoEdit), "z"),
            item("Redo", #selector(AppDelegate.redoEdit), "z", [.command, .shift]),
            .separator(),
            // For the file name field in the save panel.
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Reset All Edits", #selector(AppDelegate.resetEdits)),
        ])
        add(to: main, "Image", [
            item("Show Edit Panel", #selector(AppDelegate.toggleEditPanel), "e", []),
            .separator(),
            item("Auto Fix", #selector(AppDelegate.autoFix)),
            item("Crop", #selector(AppDelegate.cropPhoto), "c", []),
            .separator(),
            item("Rotate Right", #selector(AppDelegate.rotateRight), "r"),
            item("Rotate Left", #selector(AppDelegate.rotateLeft), "l"),
            item("Flip Horizontal", #selector(AppDelegate.flipHorizontal)),
            item("Flip Vertical", #selector(AppDelegate.flipVertical)),
        ])
        add(to: main, "View", [
            item("Play Slideshow", #selector(AppDelegate.toggleSlideshow), " ", []),
            item("Switch to Window", #selector(AppDelegate.toggleWindowMode), "f", []),
            .separator(),
            item("Next Photo", #selector(AppDelegate.nextPhoto), arrow(NSRightArrowFunctionKey), []),
            item("Previous Photo", #selector(AppDelegate.previousPhoto), arrow(NSLeftArrowFunctionKey), []),
            .separator(),
            item("Zoom In", #selector(AppDelegate.zoomIn), "+"),
            item("Zoom Out", #selector(AppDelegate.zoomOut), "-"),
            item("Zoom to Fit", #selector(AppDelegate.zoomToFit), "0"),
            item("Actual Size", #selector(AppDelegate.actualSize), "1"),
        ])
        add(to: main, "Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
        ])
        return main
    }

    private static func add(to main: NSMenu, _ title: String, _ items: [NSMenuItem]) {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        main.addItem(holder)
    }

    private static func item(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    private static func arrow(_ code: Int) -> String { String(UnicodeScalar(code)!) }
}
