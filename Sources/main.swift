// RedactBox — the instant privacy layer for macOS screen sharing & recording.
// Fully offline: no networking, no analytics, no persistence of screen content.
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
