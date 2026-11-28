// Settings.swift — preferences only (style/size/toggles). Screen content and box positions are never stored.
import AppKit

enum Settings {
    private static let d = UserDefaults.standard
    static var testing = false

    static var defaultStyle: BoxStyle {
        get { BoxStyle(rawValue: d.string(forKey: "defaultStyle") ?? "") ?? .black }
        set { if !testing { d.set(newValue.rawValue, forKey: "defaultStyle") } }
    }
    static var defaultSize: NSSize {
        get {
            let w = d.double(forKey: "defaultW"), h = d.double(forKey: "defaultH")
            return NSSize(width: w >= minSide ? w : 260, height: h >= minSide ? h : 70)
        }
        set { if !testing { d.set(Double(newValue.width), forKey: "defaultW"); d.set(Double(newValue.height), forKey: "defaultH") } }
    }
    static var solidOpacity: CGFloat {
        get { CGFloat(min(1, max(0.5, d.object(forKey: "solidOpacity") as? Double ?? 1))) }
        set { if !testing { d.set(Double(min(1, max(0.5, newValue))), forKey: "solidOpacity") } }
    }
    static var showOutline: Bool {
        get { d.bool(forKey: "showOutline") }
        set { if !testing { d.set(newValue, forKey: "showOutline") } }
    }
    /// Dock icon on by default (2.1). Off = menu-bar-only.
    static var showInDock: Bool {
        get { d.object(forKey: "showInDock") as? Bool ?? true }
        set { if !testing { d.set(newValue, forKey: "showInDock") } }
    }
    static func applyDockPolicy() {
        NSApp.setActivationPolicy(showInDock && !testing ? .regular : .accessory)
    }
    static var askedScreenRecording: Bool {
        get { d.bool(forKey: "askedScreenRecording") }
        set { if !testing { d.set(newValue, forKey: "askedScreenRecording") } }
    }
    static func tipShown(_ k: String) -> Bool { testing || (d.stringArray(forKey: "tipsShown") ?? []).contains(k) }
    static func markTip(_ k: String) {
        guard !testing else { return }
        var a = d.stringArray(forKey: "tipsShown") ?? []
        if !a.contains(k) { a.append(k); d.set(a, forKey: "tipsShown") }
    }
}
