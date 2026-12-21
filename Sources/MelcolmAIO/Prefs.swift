import AppKit
import Carbon

/// Every setting in one place. Stored in UserDefaults; views read them with @AppStorage.
enum Prefs {
    static let defaults: [String: Any] = [
        // Menu bar
        "islandSize": "large",         // icon size: small / medium / large (capped by the bar height)
        "heightMode": "menu",          // menu = match the menu bar, custom = customHeight
        "customHeight": 34.0,
        "allDisplays": false,          // one island on every display
        "barShowTimer": true,
        "barShowMusic": true,
        "liveActivities": true,
        "barOrder": "timer,music",     // which live thing the bar shows first (only one fits)
        "batteriesBar": true,          // the batteries row at the bottom of Home
        "batteryHidden": "",        // song / output / timer pop-ups under the bar
        // Spaces
        "indicatorStyle": "glow",      // glow / box
        "boxStyle": "soft",
        "focusDonePopup": true,        // "… flow completed" pop-up when a focus flow finishes
        "focusStopClock": true,        // stopping a focus stops its stopwatch
        "focusShowApps": true,         // stopping a focus shows the apps it hid            // bar boxes: outlined / soft (faint fill) / minimal (nothing)
        "showNumbers": true,
        "showAppIcons": true,
        "optionDrag": true,            // hold a key and drag any window from anywhere; drop on the bar = own Space
        "dragModifier": "option",
        "dragZones": true,             // drop a dragged window on a screen edge/corner to snap it
        "dragSpaces": true,            // drag full-screen apps on the bar to move them
        "dimOthers": false,            // false = every icon bright, the app in use underlined
        "maxIcons": 4,
        "classicSwitching": false,     // false = instant (fast) switching, true = Ctrl-arrow shortcuts with animation
        "iconClick": "app",            // app = open that app, space = only go to the Space
        // Mouse
        "hoverToOpen": false,
        "appearance": "dark",          // dark = always dark; system = follow macOS light/dark
        "reduceMotion": false,         // no sliding between pages (also follows macOS Reduce Motion)
        "pinnedPlayers": "",           // favourite players, comma separated, shown first on the hover bar
        "hoverPeek": true,             // rest on the island to open the hover bar
        "hoverBarMode": "smart",       // smart / summary / volumeBrightness / shortcuts / media
        // Pop-ups under the island when something happens
        "popSong": true, "popOutput": true, "popTimer": true, "popCharge": true, "popBattery": true, "popFocus": true, "popSpace": false,
        "shortcuts": "Google|https://google.com\nChatGPT|https://chatgpt.com\nYouTube|https://youtube.com",
        "scrollVolume": true,          // scroll on the right half = volume
        "scrollSwitches": true,
        "closeOnClickOutside": true,
        // Keyboard
        "cmdMods": "ctrlOpt",          // modifier keys used by every command
        "cmd.play.on": false, "cmd.next.on": false, "cmd.prev.on": false,
        "cmd.volUp.on": false, "cmd.volDown.on": false, "cmd.mute.on": false,
        "hotkeyToggle": true,          // opens/closes the island
        // Window views (Split, Triple, Quad)
        "viewGaps": true,              // keep a small gap between windows arranged by a window view
        // Keyboard block (the block itself always starts off; it isn't saved)
        "keyBlockPopup": true,
        // Hint lines (Settings ▸ Display & Colors ▸ Hints and small print)
        "showSpaceHint": true, "hint.artwork": true, "hint.links": true, "hint.pictures": true, "hintsAutoHide": true,         // show the key you pressed in the middle of the screen (one every 3 s)
    ]

    static func register() { UserDefaults.standard.register(defaults: defaults) }
    static func reset() { defaults.keys.forEach { UserDefaults.standard.removeObject(forKey: $0) } }

    static var d: UserDefaults { .standard }

    /// Settings that only remember where you are in the app (which tab is open, which spot is picked).
    /// Changing them never needs the bar re-measured or the hotkeys re-registered.
    static let viewOnly: Set<String> = ["settingsPage", "settingsSearch", "settingsInPage", "settingsOpenBar", "aboutOpen", "confirmReset", "zoneSelected", "notchHover", "draftShortcutName", "draftShortcutTarget",
                                        "utilityOpen", "advancedOpen", "showSpaceHint", "labelMain", "labelPageBar", "labelUtility", "pageTabs", "colRev"]
    private static var lastSeen: [String: NSDictionary] = [:]
    /// True when a setting other than the view-only ones changed since the last call with this `tag`.
    /// Opening a Settings tab used to re-measure the bar and re-register every hotkey; that was the lag.
    static func changed(_ tag: String) -> Bool {
        var dict = d.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "com.melcolm.allinone") ?? [:]
        for k in viewOnly { dict.removeValue(forKey: k) }
        for k in dict.keys where k.hasPrefix("hint") || k.hasPrefix("sub.") { dict.removeValue(forKey: k) }   // hint ticks and look counts
        let now = dict as NSDictionary
        defer { lastSeen[tag] = now }
        return lastSeen[tag].map { !$0.isEqual(now) } ?? true
    }
    static func bool(_ k: String) -> Bool { d.bool(forKey: k) }
}

/// The one thing shown in the bar beside the chevron. No settings: a running timer, else the music
/// while it plays, else the time.
enum BarActivity: String, CaseIterable {
    case timer, music, clock
    var title: String { self == .timer ? "Clock (timer / stopwatch)" : self == .music ? "Music" : "Time" }
    var icon: String { self == .timer ? "timer" : self == .music ? "music.note" : "clock" }
    var page: PanelPage { self == .music ? .nowPlaying : .timer }
    var showKey: String { self == .timer ? "barShowTimer" : "barShowMusic" }
    static var order: [BarActivity] {
        var l = (Prefs.d.string(forKey: "barOrder") ?? "").split(separator: ",").compactMap { BarActivity(rawValue: String($0)) }
        for a in allCases where !l.contains(a) { l.append(a) }
        return l
    }
    static func current(timerOn: Bool, musicOn: Bool) -> BarActivity? {
        timerOn ? .timer : musicOn ? .music : .clock
    }
}

/// Sizes shared by the view and the window, so the window always fits the strip exactly.
enum Layout {
    static func iconSize(_ size: String) -> CGFloat { size == "small" ? 20 : size == "large" ? 32 : 26 }
    /// The chosen icon size, shrunk if needed so it fits inside the bar.
    static func icon(forBar h: CGFloat) -> CGFloat {
        min(iconSize(Prefs.d.string(forKey: "islandSize") ?? "large"), max(14, h - 5))
    }
    static let chipGap: CGFloat = 16   // room between display boxes: a dragged (and slightly enlarged) box never overlaps the next one
    static let cellPad: CGFloat = 5       // room around each icon for its glow outline

    static func desktops(_ g: DisplayGroup) -> [SpaceItem] { g.spaces.filter { !$0.isFullscreen } }
    static func fullscreens(_ g: DisplayGroup) -> [SpaceItem] { g.spaces.filter { $0.isFullscreen } }
    static func numberCell(_ icon: CGFloat) -> CGFloat { Prefs.bool("showNumbers") ? icon * 0.7 + 2 * cellPad : 12 + 2 * cellPad }
    static func iconCell(_ icon: CGFloat, apps: Int = 1) -> CGFloat { CGFloat(apps) * icon + CGFloat(apps - 1) * 3 + 2 * cellPad }
    /// A split-view Space holds two apps; they share one box.
    static func appCount(_ m: SpacesModel?, _ s: SpaceItem) -> Int { max(1, min(2, m?.apps[s.id]?.count ?? 1)) }

    /// One box per display: [desktop number] | [full-screen app icons…]
    static func groupWidth(_ g: DisplayGroup, icon: CGFloat, m: SpacesModel? = nil) -> CGFloat {
        let f = fullscreens(g); let n = f.count
        let cells = f.reduce(CGFloat(0)) { $0 + iconCell(icon, apps: appCount(m, $1)) }
        return 16 + numberCell(icon) + (n > 0 ? 14 : 0) + cells + CGFloat(max(0, n - 1)) * 2
    }

    static func stripWidth(_ m: SpacesModel, icon: CGFloat) -> CGFloat {
        let w = m.displays.map { groupWidth($0, icon: icon, m: m) }
        return w.reduce(0, +) + CGFloat(max(0, w.count - 1)) * chipGap
    }
}

/// System-wide shortcuts (Carbon hotkeys don't need any permission).
private var hotkeyActions: [UInt32: () -> Void] = [:]

enum Hotkeys {
    private static var refs: [EventHotKeyRef] = []
    private static var installed = false
    private static var lastActions: [String: () -> Void] = [:]
    /// MASTER RULE: while a Custom hotkey is being recorded, every hotkey, double-tap and arrow shortcut is off.
    static var paused = false
    static func setPaused(_ on: Bool) {
        guard paused != on else { return }
        paused = on
        if on { refs.forEach { UnregisterEventHotKey($0) }; refs = []; hotkeyActions = [:] }
        else { reload(actions: lastActions) }
    }

    /// Keys you can assign to a command.
    static let keys: [(label: String, code: UInt32)] = [
        ("Space", 49), ("←", 123), ("→", 124), ("↑", 126), ("↓", 125),
        ("A", 0), ("B", 11), ("C", 8), ("D", 2), ("E", 14), ("F", 3), ("G", 5), ("H", 4), ("I", 34), ("J", 38), ("K", 40),
        ("L", 37), ("M", 46), ("N", 45), ("O", 31), ("P", 35), ("Q", 12), ("R", 15), ("S", 1), ("T", 17), ("U", 32),
        ("V", 9), ("W", 13), ("X", 7), ("Y", 16), ("Z", 6), ("[", 33), ("]", 30), (",", 43),
    ]
    struct Command: Identifiable {
        let id: String; let title: String; let key: String; let on: Bool
        /// Fixed commands always use their arrow key while the bar is open; they can't be given another key.
        var fixed: Bool { id == "spaceNext" || id == "spacePrev" }
    }
    /// Commands you can give your own key or double-tap to.
    static var changeable: [Command] { commands.filter { !$0.fixed } }
    /// Every command: its name, the key it starts with, and whether it starts switched on.
    static let commands: [Command] = [
        .init(id: "toggle", title: "Open or close the island", key: "Space", on: true),
        .init(id: "play", title: "Play / Pause", key: "P", on: false),
        .init(id: "next", title: "Next track", key: "N", on: false),
        .init(id: "prev", title: "Previous track", key: "B", on: false),
        .init(id: "volUp", title: "Volume up", key: "↑", on: false),
        .init(id: "volDown", title: "Volume down", key: "↓", on: false),
        .init(id: "mute", title: "Mute", key: "M", on: false),
        .init(id: "spaceNext", title: "Next Space", key: "→", on: false),
        .init(id: "spacePrev", title: "Previous Space", key: "←", on: false),
        .init(id: "settings", title: "Open or close Settings", key: ",", on: false),
    ]
    static let modifierChoices: [(id: String, label: String, flags: Int)] = [
        ("ctrlOpt", "⌃⌥", controlKey | optionKey), ("ctrlCmd", "⌃⌘", controlKey | cmdKey),
        ("optCmd", "⌥⌘", optionKey | cmdKey), ("ctrlShift", "⌃⇧", controlKey | shiftKey),
    ]
    static func onKey(_ id: String) -> String { id == "toggle" ? "hotkeyToggle" : "cmd.\(id).on" }

    /// A hotkey you recorded yourself: key code, modifier flags (Carbon) and the text to show, e.g. "49|6144|⌃⌥Space".
    struct Custom: Equatable {
        let code: UInt32, mods: UInt32, label: String
        var stored: String { "\(code)|\(mods)|\(label)" }
        init(code: UInt32, mods: UInt32, label: String) { self.code = code; self.mods = mods; self.label = label }
        init?(_ s: String?) {
            let p = (s ?? "").split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            guard p.count == 3, let c = UInt32(p[0]), let m = UInt32(p[1]) else { return nil }
            self.init(code: c, mods: m, label: p[2])
        }
    }
    static func hkKey(_ id: String) -> String { "cmd.\(id).hk" }
    static func custom(_ id: String) -> Custom? { Custom(Prefs.d.string(forKey: hkKey(id))) }
    /// Text for a recorded key: modifiers in the usual ⌃⌥⇧⌘ order, then the key.
    static func label(code: UInt32, flags: NSEvent.ModifierFlags, chars: String?) -> String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }; if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }; if flags.contains(.command) { s += "⌘" }
        if let k = keys.first(where: { $0.code == code }) { return s + k.label }
        let extra: [UInt32: String] = [36: "Return", 48: "Tab", 51: "Delete", 24: "=", 27: "-", 39: "'", 41: ";", 42: "\\", 44: "/", 47: ".", 50: "`"]
        if let e = extra[code] { return s + e }
        if let n = fnKeys[code] { return s + "F\(n)" }
        return s + (chars?.uppercased() ?? "Key \(code)")
    }
    private static let fnKeys: [UInt32: Int] = [122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6, 98: 7, 100: 8, 101: 9, 109: 10, 103: 11, 111: 12, 105: 13, 107: 14, 113: 15, 106: 16, 64: 17, 79: 18, 80: 19, 90: 20]
    static func carbon(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m = 0
        if f.contains(.control) { m |= controlKey }; if f.contains(.option) { m |= optionKey }
        if f.contains(.shift) { m |= shiftKey }; if f.contains(.command) { m |= cmdKey }
        return UInt32(m)
    }
    /// Old versions used one shared modifier set plus a key. Turn those into recorded hotkeys once.
    static func migrate() {
        let mods = UInt32(modifierChoices.first { $0.id == (Prefs.d.string(forKey: "cmdMods") ?? "ctrlOpt") }?.flags ?? (controlKey | optionKey))
        let name = modifierChoices.first { $0.id == (Prefs.d.string(forKey: "cmdMods") ?? "ctrlOpt") }?.label ?? "⌃⌥"
        for c in changeable where Prefs.d.string(forKey: hkKey(c.id)) == nil {
            guard Prefs.bool(onKey(c.id)), (Prefs.d.string(forKey: DoubleTap.prefKey(c.id)) ?? "Off") == "Off" else { continue }
            let label = Prefs.d.string(forKey: "cmd.\(c.id).key") ?? c.key
            if let code = keys.first(where: { $0.label == label })?.code {
                Prefs.d.set(Custom(code: code, mods: mods, label: name + label).stored, forKey: hkKey(c.id))
            }
        }
    }

    static func reload(actions: [String: () -> Void]) {
        lastActions = actions
        if !installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                DispatchQueue.main.async { hotkeyActions[hk.id]?() }
                return noErr
            }, 1, &spec, nil, nil)
            installed = true
        }
        DoubleTap.shared.actions = actions
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []; hotkeyActions = [:]
        migrate()
        if paused { return }
        func add(_ id: UInt32, _ code: UInt32, _ mods: UInt32, _ action: @escaping () -> Void) {
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(code, mods, EventHotKeyID(signature: OSType(0x4D4C434D), id: id), GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref); hotkeyActions[id] = action
            }
        }
        for (i, c) in commands.enumerated() where !c.fixed && Prefs.bool(onKey(c.id)) && (Prefs.d.string(forKey: DoubleTap.prefKey(c.id)) ?? "Off") == "Off" {
            if let h = custom(c.id), let act = actions[c.id] { add(UInt32(100 + i), h.code, h.mods, act) }
        }
    }
}

extension Notification.Name {
    /// Posted whenever the app opens something outside itself, so the panel can close (a master rule).
    static let melcolmOpenedOutside = Notification.Name("melcolmOpenedOutside")
    /// Posted by the panel's close button.
    static let melcolmClosePanel = Notification.Name("melcolmClosePanel")
}
func openedOutside() { NotificationCenter.default.post(name: .melcolmOpenedOutside, object: nil) }
