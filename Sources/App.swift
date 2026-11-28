// App.swift — status item, menu, URL scheme, global wiring.
import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    private var mouseMonitor: Any?

    func applicationWillFinishLaunching(_ n: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:with:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let args = CommandLine.arguments
        if args.contains("--selftest") { Settings.testing = true }
        Settings.applyDockPolicy()
        if let img = Bundle.main.image(forResource: "AppIcon") { NSApp.applicationIconImage = img }
        installMainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            b.image = makeStatusIcon(hidden: false)
            b.toolTip = "RedactBox"
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        menu.delegate = self
        menu.autoenablesItems = false
        BoxManager.shared.onChange = { [weak self] in self?.updateIcon() }

        HotKeys.shared.install(makeHotKeyDefs())

        // Clicking anywhere outside our boxes ends keyboard selection. (Mouse-only global monitor: no permission needed.)
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            BoxManager.shared.deselect(handBack: false)
        }

        if args.contains("--selftest") { SelfTest.run(args: args, statusItem: statusItem) }
    }

    func updateIcon() {
        statusItem.button?.image = makeStatusIcon(hidden: BoxManager.shared.hidden)
        let m = BoxManager.shared
        statusItem.button?.toolTip = m.boxes.isEmpty ? "RedactBox" :
            "RedactBox — \(m.boxes.count) box\(m.boxes.count == 1 ? "" : "es")\(m.hidden ? " (hidden)" : "")"
    }

    @objc func statusClicked(_ sender: NSStatusBarButton) {
        // 2.1: any click opens the menu. Boxes come from ⌃⇧R or New Box.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // Clicking the Dock icon opens Settings; right-click the Dock icon for the full menu.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        PrefsWindow.shared.show(); return false
    }
    func applicationDockMenu(_ s: NSApplication) -> NSMenu? {
        let m = NSMenu(); m.autoenablesItems = false; buildMenu(m)
        // Dock adds its own Quit; drop ours to avoid a duplicate.
        if let q = m.items.first(where: { $0.title == "Quit RedactBox" }) { m.removeItem(q) }
        return m
    }

    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let am = NSMenu()
        am.addItem(ClosureItem("About RedactBox") { NSApp.orderFrontStandardAboutPanel(nil) })
        am.addItem(.separator())
        am.addItem(ClosureItem("Settings…", key: ",", mods: [.command]) { PrefsWindow.shared.show() })
        am.addItem(.separator())
        am.addItem(NSMenuItem(title: "Hide RedactBox", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        am.addItem(ClosureItem("Quit RedactBox", key: "q", mods: [.command]) { NSApp.terminate(nil) })
        appItem.submenu = am
        let winItem = NSMenuItem(); main.addItem(winItem)
        let wm = NSMenu(title: "Window")
        wm.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        wm.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        winItem.submenu = wm
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ m: NSMenu) { buildMenu(m) }

    private func buildMenu(_ m: NSMenu) {
        m.removeAllItems()
        let bm = BoxManager.shared
        let hk: NSEvent.ModifierFlags = [.control, .shift]

        var summary = bm.boxes.isEmpty ? "No boxes" : "\(bm.boxes.count) box\(bm.boxes.count == 1 ? "" : "es")"
        if bm.pinnedCount > 0 { summary += " · \(bm.pinnedCount) pinned" }
        if bm.hidden { summary += " · hidden" }
        let head = NSMenuItem(title: summary, action: nil, keyEquivalent: ""); head.isEnabled = false
        m.addItem(head)
        m.addItem(.separator())

        let newMenu = NSMenu(); newMenu.autoenablesItems = false
        newMenu.addItem(ClosureItem("Default Box", key: "r", mods: hk) { bm.newBoxCentered(.standard) })
        newMenu.addItem(.separator())
        newMenu.addItem(ClosureItem(Preset.pill.title, key: "1", mods: hk) { bm.newBoxCentered(.pill) })
        newMenu.addItem(ClosureItem(Preset.strip.title, key: "2", mods: hk) { bm.newBoxCentered(.strip) })
        newMenu.addItem(ClosureItem(Preset.square.title, key: "3", mods: hk) { bm.newBoxCentered(.square) })
        newMenu.addItem(.separator())
        newMenu.addItem(ClosureItem("Cover Front Window", key: "f", mods: hk) { bm.matchFocusedWindow() })
        newMenu.addItem(ClosureItem("Cover Window Under Cursor", key: "w", mods: hk) { bm.matchWindowUnderCursor() })
        m.addItem(submenu("New Box", newMenu))

        let styleMenu = NSMenu(); styleMenu.autoenablesItems = false
        let cap = NSMenuItem(title: "Style for new boxes", action: nil, keyEquivalent: ""); cap.isEnabled = false
        styleMenu.addItem(cap)
        for s in BoxStyle.allCases {
            styleMenu.addItem(ClosureItem(s.menuTitle, state: Settings.defaultStyle == s) {
                Settings.defaultStyle = s
                if s.needsSnapshot { Snapshotter.shared.ensurePermission(near: nil) }
                if !s.isSolid { Tip.once("blurTip", "Blur and pixelate look clean on camera. For passwords, keys and anything truly secret, use Solid Black.", near: nil) }
            })
        }
        styleMenu.addItem(.separator())
        let tip = NSMenuItem(title: "Right-click a box to change just that box", action: nil, keyEquivalent: ""); tip.isEnabled = false
        styleMenu.addItem(tip)
        m.addItem(submenu("Styles", styleMenu))

        let target = bm.focusBox ?? bm.lastActive
        let pinTitle = target?.pin.map { "Unpin Box from \($0.owner)" } ?? "Pin Box to Its Window"
        m.addItem(ClosureItem(pinTitle, key: "p", mods: hk, enabled: !bm.boxes.isEmpty) { bm.togglePinFocused() })
        m.addItem(.separator())
        m.addItem(ClosureItem(bm.hidden ? "Show All Boxes" : "Hide All Boxes", key: "h", mods: hk, enabled: !bm.boxes.isEmpty) { bm.toggleHidden() })
        m.addItem(ClosureItem("Clear All Boxes", key: "\u{8}", mods: hk, enabled: !bm.boxes.isEmpty) { bm.clearAll() })
        m.addItem(.separator())
        m.addItem(ClosureItem("Settings…", key: ",", mods: [.command]) { PrefsWindow.shared.show() })
        m.addItem(ClosureItem("About RedactBox") {
            NSApp.activate(ignoringOtherApps: true)
            let credits = NSAttributedString(string: "The instant privacy layer for screen sharing & recording.\nOffline: no network, no analytics, nothing saved.",
                                             attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
            NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        })
        m.addItem(ClosureItem("Quit RedactBox", key: "q", mods: [.command]) { NSApp.terminate(nil) })
    }

    // redactbox://drop?preset=pill · pill · strip · square · window · front · pin · hide · show · toggle · clear
    // Handy for Stream Deck / Shortcuts. Local only.
    @objc func handleURL(_ e: NSAppleEventDescriptor, with r: NSAppleEventDescriptor) {
        guard let s = e.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue, let u = URL(string: s) else { return }
        URLCommands.handle(u)
    }
}

enum URLCommands {
    @discardableResult
    static func handle(_ u: URL) -> Bool {
        guard u.scheme?.lowercased() == "redactbox" else { return false }
        let cmd = (u.host ?? u.path).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let m = BoxManager.shared
        switch cmd {
        case "new", "drop":
            m.dropAtCursor(Preset(rawValue: q.first { $0.name == "preset" }?.value ?? "") ?? .standard)
        case "pill", "strip", "square": m.dropAtCursor(Preset(rawValue: cmd)!)
        case "window": m.matchWindowUnderCursor()
        case "front", "focused": m.matchFocusedWindow()
        case "pin": m.togglePinFocused()
        case "hide": m.hideAll()
        case "show": m.showAll()
        case "toggle": m.toggleHidden()
        case "clear": m.clearAll()
        default: NSSound.beep(); return false
        }
        return true
    }
}
