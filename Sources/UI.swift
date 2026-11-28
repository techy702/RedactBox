// UI.swift — menu bar icon, transient tips, Preferences window.
import AppKit
import ServiceManagement

func makeStatusIcon(hidden: Bool) -> NSImage {
    let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        let outer = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 3.75, width: 14.5, height: 10.5), xRadius: 3, yRadius: 3)
        outer.lineWidth = 1.5
        if hidden { outer.setLineDash([2.2, 1.6], count: 2, phase: 0) }
        NSColor.black.setStroke(); outer.stroke()
        NSColor.black.setFill()
        if !hidden {
            NSBezierPath(roundedRect: NSRect(x: 4.5, y: 8.75, width: 9, height: 3), xRadius: 1.5, yRadius: 1.5).fill()
        }
        NSBezierPath(roundedRect: NSRect(x: 4.5, y: 6, width: 5.5, height: 1.6), xRadius: 0.8, yRadius: 0.8).fill()
        return true
    }
    img.isTemplate = true
    img.accessibilityDescription = "RedactBox"
    return img
}

// MARK: - Tip HUD (first-time hints and errors only; fades out)

enum Tip {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func once(_ key: String, _ text: String, near: NSRect?) {
        guard !Settings.tipShown(key) else { return }
        Settings.markTip(key)
        show(text, near: near)
    }

    static func show(_ text: String, near: NSRect?, seconds: Double = 4.5) {
        if Settings.testing { return }
        panel?.orderOut(nil)
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let maxW: CGFloat = 340
        let br = NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: NSSize(width: maxW, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let w = ceil(br.width) + 30, h = ceil(br.height) + 20
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.level = .screenSaver; p.ignoresMouseEvents = true; p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        bg.material = .hudWindow; bg.blendingMode = .behindWindow; bg.state = .active
        bg.maskImage = roundedMask(10)
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = font; label.textColor = .white
        label.frame = NSRect(x: 15, y: 10, width: w - 30, height: h - 20)
        bg.addSubview(label)
        p.contentView = bg
        let anchor = near ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let vf = screenFor(NSPoint(x: anchor.midX, y: anchor.midY)).visibleFrame
        var o = NSPoint(x: anchor.midX - w / 2, y: anchor.minY - h - 10)
        if o.y < vf.minY { o.y = anchor.maxY + 10 }
        o.x = min(max(o.x, vf.minX + 8), vf.maxX - w - 8)
        o.y = min(max(o.y, vf.minY + 8), vf.maxY - h - 8)
        p.setFrameOrigin(o)
        p.alphaValue = 1
        p.orderFrontRegardless()
        panel = p
        hideWork?.cancel()
        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ c in c.duration = 0.35; p.animator().alphaValue = 0 },
                                                 completionHandler: { p.orderOut(nil) })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

// MARK: - Preferences

final class PrefsWindow: NSObject, NSWindowDelegate {
    static let shared = PrefsWindow()
    private(set) var window: NSWindow?
    private let stylePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let widthField = NSTextField(string: "")
    private let heightField = NSTextField(string: "")
    private let opacitySlider = NSSlider(value: 100, minValue: 50, maxValue: 100, target: nil, action: nil)
    private let opacityLabel = NSTextField(labelWithString: "100%")
    private let outlineCheck = NSButton(checkboxWithTitle: "Show a selection outline (it appears in recordings)", target: nil, action: nil)
    private let loginCheck = NSButton(checkboxWithTitle: "Launch RedactBox at login", target: nil, action: nil)
    private let dockCheck = NSButton(checkboxWithTitle: "Show RedactBox in the Dock", target: nil, action: nil)
    private let screenRecLabel = NSTextField(labelWithString: "")
    private let hotkeyLabel = NSTextField(labelWithString: "")

    func show() {
        if window == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func label(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s); l.alignment = .right; l.font = .systemFont(ofSize: 13, weight: .medium); return l
    }
    private func note(_ s: String) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s)
        l.font = .systemFont(ofSize: 11); l.textColor = .secondaryLabelColor
        l.preferredMaxLayoutWidth = 380
        return l
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 560), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "RedactBox Settings"
        w.isReleasedWhenClosed = false
        w.delegate = self

        stylePopup.addItems(withTitles: BoxStyle.allCases.map { $0.menuTitle })
        stylePopup.target = self; stylePopup.action = #selector(styleChanged)

        for f in [widthField, heightField] {
            f.alignment = .right
            f.widthAnchor.constraint(equalToConstant: 64).isActive = true
            f.target = self; f.action = #selector(sizeChanged)
            f.cell?.sendsActionOnEndEditing = true
        }
        let sizeRow = NSStackView(views: [widthField, NSTextField(labelWithString: "×"), heightField, NSTextField(labelWithString: "pt")])
        sizeRow.spacing = 6

        opacitySlider.target = self; opacitySlider.action = #selector(opacityChanged)
        opacitySlider.widthAnchor.constraint(equalToConstant: 200).isActive = true
        opacityLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let opRow = NSStackView(views: [opacitySlider, opacityLabel]); opRow.spacing = 8

        outlineCheck.target = self; outlineCheck.action = #selector(outlineChanged)
        loginCheck.target = self; loginCheck.action = #selector(loginChanged)
        dockCheck.target = self; dockCheck.action = #selector(dockChanged)

        let openSR = NSButton(title: "Open Privacy Settings…", target: self, action: #selector(openScreenRecordingSettings))
        openSR.bezelStyle = .rounded
        let srRow = NSStackView(views: [screenRecLabel, openSR]); srRow.spacing = 10

        hotkeyLabel.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)

        let grid = NSGridView(views: [
            [label("Default style:"), stylePopup],
            [NSGridCell.emptyContentView, note("Solid Black is true, irreversible redaction. Blur, pixelate and frosted look polished in tutorials but aren't meant for passwords or keys.")],
            [label("Default box size:"), sizeRow],
            [label("Solid opacity:"), opRow],
            [NSGridCell.emptyContentView, outlineCheck],
            [NSGridCell.emptyContentView, loginCheck],
            [NSGridCell.emptyContentView, dockCheck],
            [label("Screen Recording:"), srRow],
            [label("Accessibility:"), note("Not required. Hotkeys and window pinning work without it.")],
            [label("Hotkeys:"), hotkeyLabel],
            [label("Privacy:"), note("Fully offline: no network access, no analytics. Nothing on your screen is saved. Boxes and pins disappear when you quit.")],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 12
        grid.columnSpacing = 12
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -22),
        ])
        w.contentView = content
        w.setContentSize(content.fittingSize)
        w.center()
        window = w
    }

    func refresh() {
        stylePopup.selectItem(at: BoxStyle.allCases.firstIndex(of: Settings.defaultStyle) ?? 0)
        widthField.stringValue = "\(Int(Settings.defaultSize.width))"
        heightField.stringValue = "\(Int(Settings.defaultSize.height))"
        opacitySlider.doubleValue = Double(Settings.solidOpacity * 100)
        opacityLabel.stringValue = "\(Int(round(Settings.solidOpacity * 100)))%"
        outlineCheck.state = Settings.showOutline ? .on : .off
        dockCheck.state = Settings.showInDock ? .on : .off
        loginCheck.state = SMAppService.mainApp.status == .enabled ? .on : .off
        screenRecLabel.stringValue = CGPreflightScreenCaptureAccess()
            ? "Allowed (used only by Blur & Pixelate)" : "Not allowed (only Blur & Pixelate need it)"
        hotkeyLabel.stringValue = (HotKeys.shared.defs.map { d in
            "\(d.symbol)   \(d.title)" + (HotKeys.shared.isRegistered(d) ? "" : "  — in use by another app")
        } + [
            "",
            "With a box selected (click it, or right after ⌃⇧R):",
            "←↑↓→  nudge 1 pt   ⇧ = 10 pt   ⌥ = resize",
            "⌘D duplicate   ⌫ delete   Tab next box   Esc done",
            "Hold ⌘ while dragging to snap to window edges",
        ]).joined(separator: "\n")
    }

    @objc private func styleChanged() {
        let s = BoxStyle.allCases[max(0, stylePopup.indexOfSelectedItem)]
        Settings.defaultStyle = s
        if s.needsSnapshot { Snapshotter.shared.ensurePermission(near: window?.frame) }
    }
    @objc private func sizeChanged() {
        let w = min(4000, max(minSide, CGFloat(widthField.doubleValue)))
        let h = min(4000, max(minSide, CGFloat(heightField.doubleValue)))
        Settings.defaultSize = NSSize(width: w, height: h)
        refresh()
    }
    @objc private func opacityChanged() {
        let o = CGFloat(opacitySlider.doubleValue / 100)
        Settings.solidOpacity = o
        opacityLabel.stringValue = "\(Int(round(o * 100)))%"
        BoxManager.shared.applySolidOpacityToAll(o)
    }
    @objc private func outlineChanged() {
        Settings.showOutline = outlineCheck.state == .on
        BoxManager.shared.boxes.forEach { $0.boxView.updateSelection() }
    }
    @objc private func dockChanged() {
        Settings.showInDock = dockCheck.state == .on
        Settings.applyDockPolicy()
        // Switching to menu-bar-only can push the window behind others; bring it back.
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true); self.window?.makeKeyAndOrderFront(nil) }
    }
    @objc private func loginChanged() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Couldn't change Launch at Login"
            a.informativeText = "\(error.localizedDescription)\n\nYou can add RedactBox in System Settings › General › Login Items."
            a.runModal()
        }
        refresh()
    }
    @objc private func openScreenRecordingSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(u)
        }
    }
}
