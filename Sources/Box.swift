// Box.swift — the redaction box window, its view, styles and shapes.
import AppKit

let minSide: CGFloat = 10
let accentOrange = NSColor(srgbRed: 1.0, green: 0.42, blue: 0.0, alpha: 1)
let noActions: [String: CAAction] = [
    "bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "backgroundColor": NSNull(),
    "opacity": NSNull(), "cornerRadius": NSNull(), "borderWidth": NSNull(), "frame": NSNull(), "hidden": NSNull(),
]

enum BoxStyle: String, CaseIterable {
    case black, white, gray, frosted, blur, pixelate
    var title: String {
        switch self {
        case .black: return "Solid Black"
        case .white: return "Solid White"
        case .gray: return "Corporate Gray"
        case .frosted: return "Frosted Glass"
        case .blur: return "Gaussian Blur"
        case .pixelate: return "Pixelate"
        }
    }
    var menuTitle: String {
        switch self {
        case .black: return "Solid Black — true redaction (recommended)"
        case .frosted: return "Frosted Glass — native macOS blur"
        case .blur: return "Gaussian Blur — needs Screen Recording"
        case .pixelate: return "Pixelate — needs Screen Recording"
        default: return title
        }
    }
    var isSolid: Bool { self == .black || self == .white || self == .gray }
    var needsSnapshot: Bool { self == .blur || self == .pixelate }
    var solidColor: NSColor {
        switch self {
        case .white: return NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        case .gray: return NSColor(srgbRed: 0x8E / 255.0, green: 0x8E / 255.0, blue: 0x93 / 255.0, alpha: 1)
        default: return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        }
    }
}

enum Corners: String, CaseIterable {
    case square, rounded, pill
    var title: String {
        switch self {
        case .square: return "Square Corners"
        case .rounded: return "Rounded Corners"
        case .pill: return "Pill / Capsule"
        }
    }
}

enum Preset: String, CaseIterable {
    case standard, pill, strip, square
    var title: String {
        switch self {
        case .standard: return "Default Box"
        case .pill: return "Pill — names & avatars"
        case .strip: return "Strip — code lines & URL bars"
        case .square: return "Square — profile pictures"
        }
    }
    var size: NSSize {
        switch self {
        case .standard: return Settings.defaultSize
        case .pill: return NSSize(width: 180, height: 36)
        case .strip: return NSSize(width: 480, height: 22)
        case .square: return NSSize(width: 64, height: 64)
        }
    }
    var corners: Corners { self == .pill ? .pill : .square }
}

func roundedMask(_ r: CGFloat) -> NSImage {
    let side = r * 2 + 1
    let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
        return true
    }
    img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
    img.resizingMode = .stretch
    return img
}

// MARK: - Panel

final class BoxPanel: NSPanel {
    var style: BoxStyle { didSet { boxView.applyStyle() } }
    var opacity: CGFloat { didSet { boxView.applyStyle() } }
    var corners: Corners { didSet { boxView.applyStyle() } }
    var pin: Pin?
    var hiddenByPin = false
    var snapshotInFlight = false
    var boxView: BoxView { contentView as! BoxView }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(frame: NSRect, style: BoxStyle, opacity: CGFloat, corners: Corners) {
        self.style = style
        self.opacity = opacity
        self.corners = corners
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        level = .screenSaver       // set after isFloatingPanel (which resets level)
        isMovable = false          // we move it ourselves so edges can resize
        isReleasedWhenClosed = false
        sharingType = .readOnly    // must be visible in screenshots / recordings
        animationBehavior = .none
        minSize = NSSize(width: minSide, height: minSide)
        let v = BoxView(frame: NSRect(origin: .zero, size: frame.size))
        v.autoresizingMask = [.width, .height]
        contentView = v
        v.applyStyle()
    }
}

struct Edges: OptionSet {
    let rawValue: Int
    static let left = Edges(rawValue: 1), right = Edges(rawValue: 2)
    static let bottom = Edges(rawValue: 4), top = Edges(rawValue: 8)
}

final class PassthroughEffectView: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Top-most layer stack: tint (frosted), flash (opaque orange pulse) and optional selection ring.
final class OverlayView: NSView {
    let tint = CALayer(), flash = CALayer(), ring = CALayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.actions = noActions
        for l in [tint, flash, ring] { l.actions = noActions; layer?.addSublayer(l) }
        flash.backgroundColor = accentOrange.cgColor
        flash.opacity = 0
        ring.borderColor = accentOrange.cgColor
        ring.borderWidth = 0
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for l in [tint, flash, ring] { l.frame = bounds }
        CATransaction.commit()
    }
}

// MARK: - View

final class BoxView: NSView {
    private var dragEdges: Edges = []
    private var dragStartMouse = NSPoint.zero
    private var dragStartFrame = NSRect.zero
    private var tracking: NSTrackingArea?
    private var effect: PassthroughEffectView?
    let overlay: OverlayView

    override init(frame: NSRect) {
        overlay = OverlayView(frame: NSRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.actions = noActions
        layer?.masksToBounds = true
        layer?.contentsGravity = .resize
        overlay.autoresizingMask = [.width, .height]
        addSubview(overlay)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {}
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var box: BoxPanel? { window as? BoxPanel }
    var hasEffect: Bool { effect != nil }
    var debugFill: String {
        guard let c = layer?.backgroundColor, let n = NSColor(cgColor: c) else { return "none" }
        return String(format: "rgba(%.2f,%.2f,%.2f,%.2f)", n.redComponent, n.greenComponent, n.blueComponent, n.alphaComponent)
    }

    func applyStyle() {
        guard let b = box else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        overlay.tint.backgroundColor = nil
        switch b.style {
        case .black, .white, .gray:
            removeEffect()
            layer?.contents = nil
            layer?.backgroundColor = b.style.solidColor.withAlphaComponent(b.opacity).cgColor
        case .frosted:
            layer?.contents = nil
            layer?.backgroundColor = NSColor.clear.cgColor
            installEffect()
            overlay.tint.backgroundColor = NSColor(white: 0, alpha: 0.12).cgColor
        case .blur, .pixelate:
            // Opaque placeholder until the first blurred/pixelated snapshot arrives — never transparent.
            removeEffect()
            layer?.contents = nil
            layer?.backgroundColor = NSColor(srgbRed: 0.17, green: 0.17, blue: 0.18, alpha: 1).cgColor
        }
        CATransaction.commit()
        updateGeometry()
        updateSelection()
    }

    private func installEffect() {
        guard effect == nil else { return }
        let e = PassthroughEffectView(frame: bounds)
        e.material = .hudWindow
        e.blendingMode = .behindWindow
        e.state = .active
        e.autoresizingMask = [.width, .height]
        addSubview(e, positioned: .below, relativeTo: overlay)
        effect = e
    }
    private func removeEffect() { effect?.removeFromSuperview(); effect = nil }

    func cornerRadius() -> CGFloat {
        guard let b = box else { return 0 }
        let s = min(bounds.width, bounds.height)
        switch b.corners {
        case .square: return 0
        case .rounded: return min(12, s / 4)
        case .pill: return s / 2
        }
    }

    func updateGeometry() {
        let r = cornerRadius()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.cornerRadius = r
        overlay.layer?.cornerRadius = r
        overlay.layer?.masksToBounds = true
        overlay.ring.cornerRadius = r
        effect?.maskImage = r > 0 ? roundedMask(r) : nil
        CATransaction.commit()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateGeometry()
    }

    func setSnapshot(_ img: CGImage) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.contents = img
        CATransaction.commit()
    }

    func updateSelection() {
        let on = Settings.showOutline && box != nil && BoxManager.shared.selected === box
        CATransaction.begin(); CATransaction.setDisableActions(true)
        overlay.ring.borderWidth = on ? 1.5 : 0
        CATransaction.commit()
    }

    /// Opaque orange pulse. It never lowers opacity, so nothing underneath is revealed.
    func flash(times: Int = 1) {
        var n = 0
        func step() {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            overlay.flash.opacity = (n % 2 == 0) ? 1 : 0
            CATransaction.commit()
            n += 1
            if n < times * 2 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { step() } }
        }
        step()
    }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds,
                               options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    private func edges(at p: NSPoint) -> Edges {
        let t = max(3, min(8, bounds.width / 4, bounds.height / 4))
        var e: Edges = []
        if p.x <= t { e.insert(.left) } else if p.x >= bounds.width - t { e.insert(.right) }
        if p.y <= t { e.insert(.bottom) } else if p.y >= bounds.height - t { e.insert(.top) }
        return e
    }

    private func cursor(for e: Edges) -> NSCursor {
        if #available(macOS 15.0, *) {
            let pos: NSCursor.FrameResizePosition
            switch (e.contains(.left), e.contains(.right), e.contains(.top), e.contains(.bottom)) {
            case (true, _, true, _): pos = .topLeft
            case (true, _, _, true): pos = .bottomLeft
            case (_, true, true, _): pos = .topRight
            case (_, true, _, true): pos = .bottomRight
            case (true, _, _, _): pos = .left
            case (_, true, _, _): pos = .right
            case (_, _, true, _): pos = .top
            case (_, _, _, true): pos = .bottom
            default: return .openHand
            }
            return NSCursor.frameResize(position: pos, directions: .all)
        }
        if e.isEmpty { return .openHand }
        if e == .left || e == .right { return .resizeLeftRight }
        if e == .top || e == .bottom { return .resizeUpDown }
        return .crosshair
    }

    private func updateCursor(_ event: NSEvent) {
        cursor(for: edges(at: convert(event.locationInWindow, from: nil))).set()
    }
    override func cursorUpdate(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseEntered(with event: NSEvent) {
        BoxManager.shared.hovered = box
        updateCursor(event)
    }
    override func mouseExited(with event: NSEvent) {
        if BoxManager.shared.hovered === window { BoxManager.shared.hovered = nil }
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard let b = box else { return }
        BoxManager.shared.select(b, makeKey: true)
        dragEdges = edges(at: convert(event.locationInWindow, from: nil))
        dragStartMouse = NSEvent.mouseLocation
        dragStartFrame = b.frame
        BoxManager.shared.beginDrag(b)
        if dragEdges.isEmpty { NSCursor.closedHand.set() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let w = window else { return }
        let m = NSEvent.mouseLocation
        let dx = m.x - dragStartMouse.x, dy = m.y - dragStartMouse.y
        var f = dragStartFrame
        if dragEdges.isEmpty {
            f.origin.x += dx; f.origin.y += dy
        } else {
            if dragEdges.contains(.right) { f.size.width = max(minSide, dragStartFrame.width + dx) }
            if dragEdges.contains(.left) {
                let nw = max(minSide, dragStartFrame.width - dx)
                f.origin.x = dragStartFrame.maxX - nw; f.size.width = nw
            }
            if dragEdges.contains(.top) { f.size.height = max(minSide, dragStartFrame.height + dy) }
            if dragEdges.contains(.bottom) {
                let nh = max(minSide, dragStartFrame.height - dy)
                f.origin.y = dragStartFrame.maxY - nh; f.size.height = nh
            }
        }
        // Hold ⌘ while dragging/resizing to snap edges to nearby window and screen edges.
        if event.modifierFlags.contains(.command) {
            let t = BoxManager.shared.snapTargets
            f = dragEdges.isEmpty ? Snap.move(f, t) : Snap.resize(f, dragEdges, t)
        }
        w.setFrame(f.snapped, display: true)
    }

    override func mouseUp(with event: NSEvent) {
        if let b = box { BoxManager.shared.endDrag(b) }
        updateCursor(event)
    }

    // MARK: Keyboard (when a box is selected)

    override func keyDown(with event: NSEvent) {
        guard let w = box else { return }
        let m = BoxManager.shared
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        let resize = event.modifierFlags.contains(.option)
        var f = w.frame
        switch event.keyCode {
        case 51, 117: m.remove(w); return                     // delete / forward delete
        case 53, 36, 76: m.deselect(handBack: true); return   // esc / return / enter: done
        case 48: m.selectNext(after: w); return               // tab: next box
        case 123: if resize { f.size.width = max(minSide, f.width - step) } else { f.origin.x -= step }
        case 124: if resize { f.size.width += step } else { f.origin.x += step }
        case 125: if resize { let nh = max(minSide, f.height - step); f.origin.y += f.height - nh; f.size.height = nh } else { f.origin.y -= step }
        case 126: if resize { f.origin.y -= step; f.size.height += step } else { f.origin.y += step }
        default:
            if event.charactersIgnoringModifiers == "d" && event.modifierFlags.contains(.command) {
                m.duplicate(w); return
            }
            super.keyDown(with: event); return
        }
        w.setFrame(f.snapped, display: true)
        m.boxMoved(w)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let b = box else { return nil }
        return BoxManager.shared.contextMenu(for: b)
    }
}

// MARK: - Snapping

enum Snap {
    static let threshold: CGFloat = 10
    static func nearest(_ v: CGFloat, _ cands: [CGFloat]) -> CGFloat? {
        var best: CGFloat?
        for c in cands where abs(c - v) < threshold {
            if best == nil || abs(c - v) < abs(best! - v) { best = c }
        }
        return best
    }
    private static func smaller(_ a: CGFloat?, _ b: CGFloat?) -> CGFloat? {
        switch (a, b) {
        case let (x?, y?): return abs(x) <= abs(y) ? x : y
        case let (x?, nil): return x
        case let (nil, y?): return y
        default: return nil
        }
    }
    static func move(_ f: NSRect, _ ts: [NSRect]) -> NSRect {
        var f = f
        let xs = ts.flatMap { [$0.minX, $0.maxX] }, ys = ts.flatMap { [$0.minY, $0.maxY] }
        if let d = smaller(nearest(f.minX, xs).map { $0 - f.minX }, nearest(f.maxX, xs).map { $0 - f.maxX }) { f.origin.x += d }
        if let d = smaller(nearest(f.minY, ys).map { $0 - f.minY }, nearest(f.maxY, ys).map { $0 - f.maxY }) { f.origin.y += d }
        return f
    }
    static func resize(_ f: NSRect, _ e: Edges, _ ts: [NSRect]) -> NSRect {
        var f = f
        let xs = ts.flatMap { [$0.minX, $0.maxX] }, ys = ts.flatMap { [$0.minY, $0.maxY] }
        if e.contains(.right), let v = nearest(f.maxX, xs), v - f.minX >= minSide { f.size.width = v - f.minX }
        if e.contains(.left), let v = nearest(f.minX, xs), f.maxX - v >= minSide { f.size.width = f.maxX - v; f.origin.x = v }
        if e.contains(.top), let v = nearest(f.maxY, ys), v - f.minY >= minSide { f.size.height = v - f.minY }
        if e.contains(.bottom), let v = nearest(f.minY, ys), f.maxY - v >= minSide { f.size.height = f.maxY - v; f.origin.y = v }
        return f
    }
}
