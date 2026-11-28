// RBMover — test helper: a plain window that moves, resizes, minimizes, restores and closes
// itself on a fixed schedule so RedactBox's pinning can be verified without any permissions.
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 500, height: 320),
                 styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
w.title = "RBMover"
w.isReleasedWhenClosed = false
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
at(2.0) { w.setFrame(w.frame.offsetBy(dx: 150, dy: -80), display: true) }
at(3.5) { var f = w.frame; f.size.width += 200; f.size.height += 100; f.origin.y -= 100; w.setFrame(f, display: true) }
at(5.0) { w.miniaturize(nil) }
at(7.0) { w.deminiaturize(nil) }
at(9.5) { w.close() }
at(11.5) { exit(0) }
app.run()
