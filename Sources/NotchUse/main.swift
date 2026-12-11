import AppKit

// Entry point. NotchUse has no Dock icon and no menu bar: it lives in the notch.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
