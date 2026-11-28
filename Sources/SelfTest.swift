// SelfTest.swift — `RedactBox --selftest`
// Headless checks only: it never creates or shows a box on screen. Verifies hotkey registration,
// the status item, preset sizes, rect snapping and the pin-anchoring math with synthetic window
// rects. Writes /tmp/redactbox-selftest.txt and quits.
import AppKit

enum SelfTest {
    static var lines: [String] = []
    static var fails = 0
    static func check(_ ok: Bool, _ msg: String) { lines.append((ok ? "PASS " : "FAIL ") + msg); if !ok { fails += 1 } }
    static func eq(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5
    }
    static func win(_ r: CGRect) -> WinInfo { WinInfo(id: 1, pid: 1, owner: "Test", bounds: r, onscreen: true, layer: 0, alpha: 1) }

    static func run(args: [String], statusItem: NSStatusItem) {
        let m = BoxManager.shared
        check(statusItem.button?.image != nil, "status item has icon")
        check(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool == false, "LSUIElement = false (Dock icon allowed)")
        check(Bundle.main.image(forResource: "AppIcon") != nil, "AppIcon bundled")
        check(NSApp.activationPolicy() == .accessory, "selftest stays out of the Dock")
        for d in HotKeys.shared.defs { check(HotKeys.shared.isRegistered(d), "hotkey \(d.symbol) registered") }
        check(m.boxes.isEmpty, "no boxes on screen at launch")

        check(Preset.pill.size == NSSize(width: 180, height: 36), "preset pill 180×36")
        check(Preset.strip.size == NSSize(width: 480, height: 22), "preset strip 480×22")
        check(Preset.square.size == NSSize(width: 64, height: 64), "preset square 64×64")
        check(NSRect(x: 10.5, y: 20.5, width: 180, height: 36).snapped.size == NSSize(width: 180, height: 36), "snapped keeps size")
        check(BoxStyle.black.isSolid && !BoxStyle.blur.isSolid && BoxStyle.pixelate.needsSnapshot && !BoxStyle.frosted.needsSnapshot, "style flags")

        // Pin math (CG coordinates, top-left origin)
        let w0 = CGRect(x: 100, y: 100, width: 800, height: 600)
        let moved = CGRect(x: 300, y: 50, width: 800, height: 600)
        let grown = CGRect(x: 300, y: 50, width: 1000, height: 700)
        let tlBox = CGRect(x: 120, y: 140, width: 200, height: 30)
        let p1 = Pin(window: win(w0), box: tlBox)
        check(!p1.fill && !p1.anchorRight && !p1.anchorBottom, "pin: top-left anchor chosen")
        check(eq(p1.boxRect(window: moved, size: tlBox.size), CGRect(x: 320, y: 90, width: 200, height: 30)), "pin: top-left follows move")
        check(eq(p1.boxRect(window: grown, size: tlBox.size), CGRect(x: 320, y: 90, width: 200, height: 30)), "pin: top-left stays put on resize")
        let brBox = CGRect(x: 760, y: 660, width: 120, height: 24)
        let p2 = Pin(window: win(w0), box: brBox)
        check(p2.anchorRight && p2.anchorBottom, "pin: right+bottom anchor chosen")
        check(eq(p2.boxRect(window: grown, size: brBox.size), CGRect(x: 1160, y: 710, width: 120, height: 24)), "pin: right+bottom follows resize")
        let p3 = Pin(window: win(w0), box: CGRect(x: 102, y: 98, width: 796, height: 604))
        check(p3.fill, "pin: fill mode within 8pt")
        check(eq(p3.boxRect(window: grown, size: .zero), CGRect(x: 302, y: 48, width: 996, height: 704)), "pin: fill follows size")
        let r = NSRect(x: 40, y: 50, width: 300, height: 120)
        check(eq(cgToNS(nsToCG(r)), r), "CG↔AppKit rect round-trip")
        check(URLCommands.handle(URL(string: "https://example.com")!) == false, "URL handler ignores other schemes")
        check(m.boxes.isEmpty, "still no boxes at end")

        lines.append(fails == 0 ? "ALL PASS" : "\(fails) FAILED")
        try? lines.joined(separator: "\n").write(toFile: "/tmp/redactbox-selftest.txt", atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
