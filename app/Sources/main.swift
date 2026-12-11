// Tessera — a window tiler whose layout engine is written in Faber.
// This file is the process entry point; the app lives in AppDelegate.

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Start as a menubar-only app; AppDelegate switches to a regular (Dock) app
// whenever the main window is open.
app.setActivationPolicy(.accessory)
app.run()
