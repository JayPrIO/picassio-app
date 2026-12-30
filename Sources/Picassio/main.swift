import AppKit

// Picassio has its own two window modes, so leave out the menu items macOS adds
// for its full screen and window tabs.
UserDefaults.standard.register(defaults: ["NSFullScreenMenuItemEverywhere": false])
NSWindow.allowsAutomaticWindowTabbing = false

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.mainMenu = MainMenu.build()
app.run()
