// BoxManager.swift — creates, selects, styles, pins and removes boxes.
import AppKit

final class BoxManager: NSObject {
    static let shared = BoxManager()
    private(set) var boxes: [BoxPanel] = []
    weak var hovered: BoxPanel?
    private(set) weak var selected: BoxPanel?
    private(set) weak var lastActive: BoxPanel?
    private weak var dragging: BoxPanel?
    private(set) var hidden = false
    private(set) var snapTargets: [NSRect] = []
    private var cascade = 0
    private var pinTimer: Timer?
    private var snapTimer: Timer?
    var onChange: (() -> Void)?

    /// The box hotkeys act on: the selected one, else the one under the mouse.
    var focusBox: BoxPanel? { selected ?? hovered }
    var pinnedCount: Int { boxes.filter { $0.pin != nil }.count }

    // MARK: Create

    @discardableResult
    func create(frame: NSRect, style: BoxStyle? = nil, corners: Corners = .square) -> BoxPanel {
        let p = BoxPanel(frame: frame.snapped, style: style ?? Settings.defaultStyle,
                         opacity: Settings.solidOpacity, corners: corners)
        boxes.append(p)
        if hidden { showAll() }
        p.orderFrontRegardless()
        lastActive = p
        styleChanged(p)
        onChange?()
        return p
    }

    /// Menu / status-icon click: centered on the screen the mouse is on.
    func newBoxCentered(_ preset: Preset = .standard) {
        let screen = screenFor(NSEvent.mouseLocation)
        let s = preset.size
        let off = CGFloat(cascade % 8) * 24
        cascade += 1
        let vf = screen.visibleFrame
        let b = create(frame: NSRect(x: vf.midX - s.width / 2 + off, y: vf.midY - s.height / 2 - off, width: s.width, height: s.height),
                       corners: preset.corners)
        select(b, makeKey: true)
    }

    /// Hotkey: centered under the mouse, selected so arrow keys work immediately.
    func dropAtCursor(_ preset: Preset = .standard) {
        let m = NSEvent.mouseLocation
        let s = preset.size
        var f = NSRect(x: m.x - s.width / 2, y: m.y - s.height / 2, width: s.width, height: s.height)
        let sf = screenFor(m).frame
        f.origin.x = min(max(f.minX, sf.minX), sf.maxX - f.width)
        f.origin.y = min(max(f.minY, sf.minY), sf.maxY - f.height)
        let b = create(frame: f, corners: preset.corners)
        select(b, makeKey: true)
    }

    /// Hotkey ⌃⇧1/2/3: reshape the active box (keeping its center), or drop a new one.
    func applyPreset(_ p: Preset) {
        guard let b = focusBox else { dropAtCursor(p); return }
        let c = NSPoint(x: b.frame.midX, y: b.frame.midY), s = p.size
        b.corners = p.corners
        b.setFrame(NSRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height).snapped, display: true)
        boxMoved(b)
    }

    func duplicate(_ b: BoxPanel) {
        let n = create(frame: b.frame.offsetBy(dx: 20, dy: -20), style: b.style, corners: b.corners)
        n.opacity = b.opacity
        select(n, makeKey: true)
    }

    // MARK: Window matching

    private func cover(_ w: WinInfo, with box: BoxPanel?) {
        let f = cgToNS(w.bounds).snapped
        let b = box ?? create(frame: f)
        b.setFrame(f, display: true)
        select(b, makeKey: true)
        boxMoved(b)
    }
    func matchWindowUnderCursor() {
        guard let w = WindowList.windowAt(NSEvent.mouseLocation) else {
            NSSound.beep(); Tip.show("Hover over a window, then press ⌃⇧W to cover it.", near: nil); return
        }
        cover(w, with: focusBox)
    }
    func matchFocusedWindow() {
        guard let w = WindowList.focusedWindow() else {
            NSSound.beep(); Tip.show("No front window found to cover.", near: nil); return
        }
        cover(w, with: focusBox)
    }
    func matchWindowUnderBox(_ b: BoxPanel) {
        guard let w = WindowList.windowAt(NSPoint(x: b.frame.midX, y: b.frame.midY)) else {
            NSSound.beep(); Tip.show("There's no window under this box.", near: b.frame); return
        }
        cover(w, with: b)
    }

    // MARK: Pinning

    func togglePinFocused() {
        guard let b = focusBox ?? lastActive ?? boxes.last else {
            NSSound.beep(); Tip.show("Drop a box over a window first (⌃⇧R), then pin it.", near: nil); return
        }
        b.pin == nil ? pin(b) : unpin(b)
    }

    func pin(_ b: BoxPanel) {
        guard let w = WindowList.windowAt(NSPoint(x: b.frame.midX, y: b.frame.midY)) else {
            NSSound.beep(); Tip.show("Move the box over a window first, then pin it.", near: b.frame); return
        }
        b.pin = Pin(window: w, box: nsToCG(b.frame))
        b.boxView.flash(times: 1)
        startPinTimer()
        onChange?()
    }

    func unpin(_ b: BoxPanel, windowGone: Bool = false) {
        b.pin = nil
        if b.hiddenByPin {
            b.hiddenByPin = false
            if !hidden { b.orderFrontRegardless() }
        }
        if windowGone { b.boxView.flash(times: 3) }
        onChange?()
    }

    /// Re-anchor a pinned box after the user moved/resized it.
    func boxMoved(_ b: BoxPanel) {
        guard let p = b.pin, let w = WindowList.info(p.windowID) else { return }
        p.update(box: nsToCG(b.frame), window: w.bounds)
    }

    private func startPinTimer() {
        guard pinTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tickPins() }
        RunLoop.main.add(t, forMode: .common)
        pinTimer = t
    }

    func tickPins() {
        let pinned = boxes.filter { $0.pin != nil }
        if pinned.isEmpty { pinTimer?.invalidate(); pinTimer = nil; return }
        for b in pinned {
            guard let p = b.pin, b !== dragging else { continue }
            guard let w = WindowList.info(p.windowID) else { unpin(b, windowGone: true); continue }
            if !w.onscreen {               // minimized, app hidden, or on another Space
                if !b.hiddenByPin { b.hiddenByPin = true; b.orderOut(nil) }
                continue
            }
            let target = cgToNS(p.boxRect(window: w.bounds, size: b.frame.size)).snapped
            if target != b.frame { b.setFrame(target, display: true) }
            if b.hiddenByPin {             // move first, then show — never shows at a stale spot
                b.hiddenByPin = false
                if !hidden { b.orderFrontRegardless() }
            }
        }
    }

    // MARK: Drag support

    func beginDrag(_ b: BoxPanel) {
        dragging = b
        snapTargets = WindowList.onScreen().filter(WindowList.isCandidate).map { cgToNS($0.bounds) }
            + NSScreen.screens.map { $0.visibleFrame }
    }
    func endDrag(_ b: BoxPanel) {
        if dragging === b { dragging = nil }
        boxMoved(b)
    }

    // MARK: Selection

    func select(_ b: BoxPanel, makeKey: Bool) {
        let old = selected
        selected = b
        lastActive = b
        if !b.hiddenByPin && !hidden {
            if makeKey {
                b.makeKeyAndOrderFront(nil)   // non-activating panel: takes arrow keys without activating RedactBox
                b.makeFirstResponder(b.contentView)
            } else {
                b.orderFrontRegardless()
            }
        }
        old?.boxView.updateSelection()
        b.boxView.updateSelection()
    }

    func deselect(handBack: Bool) {
        guard let b = selected else { return }
        selected = nil
        b.boxView.updateSelection()
        if handBack && b.isKeyWindow {
            b.resignKey()
            if let app = NSWorkspace.shared.frontmostApplication, app != NSRunningApplication.current {
                app.activate(options: [])
            }
        }
    }

    func selectNext(after b: BoxPanel) {
        guard let i = boxes.firstIndex(where: { $0 === b }), boxes.count > 1 else { return }
        select(boxes[(i + 1) % boxes.count], makeKey: true)
    }

    // MARK: Styles

    func setStyle(_ s: BoxStyle, for b: BoxPanel) { b.style = s; styleChanged(b) }
    func setOpacity(_ o: CGFloat, for b: BoxPanel) { b.opacity = min(1, max(0.5, o)); styleChanged(b) }
    func setCorners(_ c: Corners, for b: BoxPanel) { b.corners = c }
    func applySolidOpacityToAll(_ o: CGFloat) { boxes.filter { $0.style.isSolid }.forEach { $0.opacity = o } }

    func styleChanged(_ b: BoxPanel) {
        if b.style.needsSnapshot {
            Snapshotter.shared.ensurePermission(near: b.frame)
            startSnapTimer()
        }
        if !b.style.isSolid {
            Tip.once("blurTip", "Blur and pixelate look clean on camera. For passwords, keys and anything truly secret, use Solid Black.", near: b.frame)
        } else if b.opacity < 0.999 {
            Tip.once("opacityTip", "Below 100% opacity, what's underneath can show through.", near: b.frame)
        }
    }

    private func startSnapTimer() {
        guard snapTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 8.0, repeats: true) { [weak self] _ in self?.tickSnapshots() }
        RunLoop.main.add(t, forMode: .common)
        snapTimer = t
    }

    private func tickSnapshots() {
        let targets = boxes.filter { $0.style.needsSnapshot }
        if targets.isEmpty { snapTimer?.invalidate(); snapTimer = nil; return }
        guard Snapshotter.shared.hasPermission else { return }
        for b in targets where b.isVisible && !b.snapshotInFlight {
            b.snapshotInFlight = true
            let style = b.style
            Snapshotter.shared.snapshot(of: b.frame, style: style) { [weak b] img in
                guard let b else { return }
                b.snapshotInFlight = false
                if let img, b.style == style { b.boxView.setSnapshot(img) }
            }
        }
    }

    // MARK: Remove / hide

    func remove(_ b: BoxPanel) {
        b.pin = nil
        b.orderOut(nil)
        b.close()
        boxes.removeAll { $0 === b }
        if hovered === b { hovered = nil }
        if selected === b { selected = nil }
        onChange?()
    }
    func clearAll() {
        boxes.forEach { $0.pin = nil; $0.orderOut(nil); $0.close() }
        boxes.removeAll()
        hovered = nil; selected = nil; cascade = 0
        onChange?()
    }
    func hideAll() { boxes.forEach { $0.orderOut(nil) }; hidden = true; onChange?() }
    func showAll() {
        hidden = false
        boxes.filter { !$0.hiddenByPin }.forEach { $0.orderFrontRegardless() }
        onChange?()
    }
    func toggleHidden() { hidden ? showAll() : hideAll() }

    // MARK: Box context menu

    func contextMenu(for b: BoxPanel) -> NSMenu {
        let m = NSMenu(); m.autoenablesItems = false
        let styleMenu = NSMenu(); styleMenu.autoenablesItems = false
        for s in BoxStyle.allCases {
            styleMenu.addItem(ClosureItem(s.menuTitle, state: b.style == s) { [weak b] in if let b { self.setStyle(s, for: b) } })
        }
        let shapeMenu = NSMenu(); shapeMenu.autoenablesItems = false
        for c in Corners.allCases {
            shapeMenu.addItem(ClosureItem(c.title, state: b.corners == c) { [weak b] in if let b { self.setCorners(c, for: b) } })
        }
        shapeMenu.addItem(.separator())
        for p in [Preset.pill, .strip, .square] {
            shapeMenu.addItem(ClosureItem("Resize to " + p.title) { [weak b] in
                guard let b else { return }
                self.select(b, makeKey: false); self.applyPreset(p)
            })
        }
        let opMenu = NSMenu(); opMenu.autoenablesItems = false
        for o in [1.0, 0.9, 0.75, 0.6, 0.5] {
            opMenu.addItem(ClosureItem("\(Int(o * 100))%", state: abs(b.opacity - o) < 0.01, enabled: b.style.isSolid) { [weak b] in
                if let b { self.setOpacity(o, for: b) }
            })
        }
        m.addItem(submenu("Style", styleMenu))
        m.addItem(submenu("Shape", shapeMenu))
        m.addItem(submenu("Opacity", opMenu))
        m.addItem(.separator())
        m.addItem(ClosureItem("Match Window Under Box") { [weak b] in if let b { self.matchWindowUnderBox(b) } })
        if let p = b.pin {
            m.addItem(ClosureItem("Unpin from \(p.owner)", key: "p", mods: [.control, .shift]) { [weak b] in if let b { self.unpin(b) } })
        } else {
            m.addItem(ClosureItem("Pin to Window Under Box", key: "p", mods: [.control, .shift]) { [weak b] in if let b { self.pin(b) } })
        }
        m.addItem(.separator())
        m.addItem(ClosureItem("Duplicate", key: "d", mods: [.command]) { [weak b] in if let b { self.duplicate(b) } })
        m.addItem(ClosureItem("Delete Box", key: "\u{8}", mods: []) { [weak b] in if let b { self.remove(b) } })
        return m
    }
}

func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
    let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    i.submenu = menu
    return i
}

final class ClosureItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, key: String = "", mods: NSEvent.ModifierFlags = [], state: Bool = false,
         enabled: Bool = true, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        if !key.isEmpty { keyEquivalentModifierMask = mods }
        self.state = state ? .on : .off
        isEnabled = enabled
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}
