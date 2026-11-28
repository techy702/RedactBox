// HotKeys.swift — system-wide shortcuts via Carbon RegisterEventHotKey.
// Carbon hotkeys need NO Accessibility or Input Monitoring permission, and they only fire for
// the exact combos we register (we never see any other keystrokes).
import AppKit
import Carbon.HIToolbox

struct HotKeyDef {
    let id: UInt32
    let keyCode: UInt32
    let menuKey: String     // NSMenuItem keyEquivalent (display only)
    let symbol: String      // shown in Preferences
    let title: String
    let action: () -> Void
}

final class HotKeys {
    static let shared = HotKeys()
    static let mods = UInt32(controlKey | shiftKey)
    private(set) var defs: [HotKeyDef] = []
    private(set) var registered: [UInt32: Bool] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    func install(_ defs: [HotKeyDef]) {
        self.defs = defs
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if st == noErr {
                let id = hk.id
                DispatchQueue.main.async { HotKeys.shared.fire(id) }
            }
            return noErr
        }, 1, &spec, nil, &handler)
        for d in defs {
            var ref: EventHotKeyRef?
            let st = RegisterEventHotKey(d.keyCode, HotKeys.mods, EventHotKeyID(signature: 0x5242_4F58 /* RBOX */, id: d.id),
                                         GetApplicationEventTarget(), 0, &ref)
            registered[d.id] = (st == noErr && ref != nil)
            if let ref { refs.append(ref) }
        }
    }

    func fire(_ id: UInt32) { defs.first { $0.id == id }?.action() }
    func isRegistered(_ d: HotKeyDef) -> Bool { registered[d.id] == true }
}

enum KeyCodes {
    static let r: UInt32 = 0x0F, one: UInt32 = 0x12, two: UInt32 = 0x13, three: UInt32 = 0x14
    static let w: UInt32 = 0x0D, f: UInt32 = 0x03, p: UInt32 = 0x23, h: UInt32 = 0x04, delete: UInt32 = 0x33
}

func makeHotKeyDefs() -> [HotKeyDef] {
    let m = BoxManager.shared
    return [
        HotKeyDef(id: 1, keyCode: KeyCodes.r, menuKey: "r", symbol: "⌃⇧R", title: "Drop a box under the cursor") { m.dropAtCursor(.standard) },
        HotKeyDef(id: 2, keyCode: KeyCodes.one, menuKey: "1", symbol: "⌃⇧1", title: "Pill (active box, or drop a new one)") { m.applyPreset(.pill) },
        HotKeyDef(id: 3, keyCode: KeyCodes.two, menuKey: "2", symbol: "⌃⇧2", title: "Strip (active box, or drop a new one)") { m.applyPreset(.strip) },
        HotKeyDef(id: 4, keyCode: KeyCodes.three, menuKey: "3", symbol: "⌃⇧3", title: "Square (active box, or drop a new one)") { m.applyPreset(.square) },
        HotKeyDef(id: 5, keyCode: KeyCodes.w, menuKey: "w", symbol: "⌃⇧W", title: "Cover the window under the cursor") { m.matchWindowUnderCursor() },
        HotKeyDef(id: 6, keyCode: KeyCodes.f, menuKey: "f", symbol: "⌃⇧F", title: "Cover the front app's window") { m.matchFocusedWindow() },
        HotKeyDef(id: 7, keyCode: KeyCodes.p, menuKey: "p", symbol: "⌃⇧P", title: "Pin / unpin the active box to its window") { m.togglePinFocused() },
        HotKeyDef(id: 8, keyCode: KeyCodes.h, menuKey: "h", symbol: "⌃⇧H", title: "Hide / show all boxes") { m.toggleHidden() },
        HotKeyDef(id: 9, keyCode: KeyCodes.delete, menuKey: "\u{8}", symbol: "⌃⇧⌫", title: "Clear all boxes") { m.clearAll() },
    ]
}
