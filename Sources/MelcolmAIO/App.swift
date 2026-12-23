import AppKit
import Combine
import ServiceManagement
import SwiftUI

final class IslandState: ObservableObject {
    @Published var expanded = false
    @Published var page: PanelPage = .home
    @Published var byHover = false             // opened by resting the mouse on it, not by a click or hotkey
    @Published var notchWidth: CGFloat = 0     // 0 = this screen has no notch
    @Published var barHeight: CGFloat = 32
    @Published var leftWing: CGFloat = 130
    @Published var rightWing: CGFloat = 130
    @Published var peek: Peek?
    @Published var peekExtra: CGFloat = 0     // room added on each side for the hover bar; the top bar never moves
    @Published var iconSize: CGFloat = 20
    /// Widest the song name may be on the closed bar; shrinks so the bar never reaches the menus or status icons.
    @Published var titleCap: CGFloat = 120
    /// True when the app's menus reach the notch: the Spaces strip moves right of the notch so no menu is covered.
    @Published var stripRight = false
    /// How many display boxes sit left of the notch (the rest go right). 0 when menus would be covered.
    @Published var leftDisplays = 1
    /// Collapsed, the island sits beside the notch instead of wrapping around it, so it is as short as on any other screen.
    var displayID: CGDirectDisplayID = 0
    var collapsedWidth: CGFloat { leftWing + rightWing }
    /// The open panel is centred, so on a notched screen it is symmetric around the notch.
    /// The front app's menus run too far right for anything to sit left of the notch.
    @Published var menusInTheWay = false
    /// The panel keeps its usual size and only grows when the bar truly needs more room.
    /// With menus in the way it hugs the notch (nothing on the left) instead of reaching out over them.
    /// Width of the vertical volume bar on the right edge of the open panel.
    static let volumeStrip: CGFloat = 30
    var expandedWidth: CGFloat {
        if menusInTheWay && notchWidth > 0 { return max(AppDelegate.expandedSize.width, notchWidth + leftWing + rightWing) + Self.volumeStrip }
        return max(AppDelegate.expandedSize.width, notchWidth > 0 ? 2 * max(leftWing, rightWing) + notchWidth : collapsedWidth) + Self.volumeStrip
    }
    /// How much of the open panel's top row sits left of the notch.
    var expandedLeft: CGFloat { menusInTheWay ? leftWing : (expandedWidth - notchWidth) / 2 }

    struct Peek: Equatable {
        var text: String
        var icon: String
        var value: Double? = nil
        var image: NSImage? = nil
        var kind: Kind = .text
        var rows = 1            // media bar: one row per player that is playing
        var drop: DropZone = .none      // drop banner: which zone the dragged app is over
        enum DropZone { case none, desktop, slot }
        enum Kind { case text, volumeBrightness, shortcuts, media, drop }
        var height: CGFloat { kind == .text ? AppDelegate.peekHeight : kind == .media ? 40 * CGFloat(max(1, rows)) : kind == .drop ? 72 : 40 }
    }
}

/// Lets the very first click land on a button instead of just focusing the panel.
final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let sound = SoundModel()
    let playing = NowPlayingModel()
    let timer = TimerModel()
    let system = SystemModel()
    let levels = AudioLevels()
    let batteries = BatteryModel()
    let network = NetworkModel()
    let focus = FocusModel()
    var islands: [Island] = []
    var bag = Set<AnyCancellable>()
    /// For screenshots: `-debugTallPanel 1300` makes the open panel that tall, so a whole Settings page fits.
    static let expandedSize = CGSize(width: 480, height: max(480, CGFloat(UserDefaults.standard.double(forKey: "debugTallPanel"))))
    static let peekHeight: CGFloat = 28

    func applicationDidFinishLaunching(_ note: Notification) {
        History.shared.start(sound: sound, system: system)
        network.onChange = { [system] in system.refresh() }   // Wi-Fi / Bluetooth changes show on the bar at once
        let ds = UserDefaults.standard.double(forKey: "debugSeek")
        if ds > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.playing.seek(ds) } }
        if UserDefaults.standard.bool(forKey: "debugToggle") {
            for (i, t) in [8.0, 14.0, 20.0].enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                BrowserMedia.log("debugToggle \(i) app=\(self.playing.app) playing=\(self.playing.playing) main=\(String(describing: self.playing.mainResult))")
                self.playing.playPause()
            } }
        }
        if UserDefaults.standard.bool(forKey: "debugSpacesDry") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Tiler.minimizeSpaces(dry: true) } }
        Prefs.register()
        Tiler.watch()
        NSApp.setActivationPolicy(.accessory)
        rebuildIslands()
        OptionDrag.shared.islands = { [weak self] in
            (self?.islands ?? []).compactMap { i in i.panel.map { ($0.frame, i.screenID, SpacesModel.uuid(of: i.screen), i.spaces) } }
        }
        OptionDrag.shared.onDragStart = { [weak self] in
            self?.islands.filter { $0.state.expanded }.forEach { $0.setExpanded(false) }
        }
        OptionDrag.shared.onDropToBar = { [weak self] screen, name in
            guard let i = self?.islands.first(where: { $0.screenID == screen }) ?? self?.islands.first else { return }
            i.peek(.init(text: "\(name) → new Space", icon: "plus.rectangle.on.rectangle"), for: 2.2)
        }
        SpaceDragModel.shared.windowMinX = { [weak self] s in
            self?.islands.first(where: { $0.screenID == s })?.panel?.frame.minX ?? 0
        }
        SpaceDragModel.shared.onHint = { [weak self] screen, text in
            guard let i = self?.islands.first(where: { $0.screenID == screen }) ?? self?.islands.first else { return }
            if let text {
                let zone: IslandState.Peek.DropZone = text.contains("leaves full screen") ? .desktop : text.contains("goes into") ? .slot : .none
                i.peek(.init(text: text, icon: "macwindow.and.arrow.down", kind: .drop, drop: zone), for: 0)
            } else { i.endPeek() }
        }
        ArrowKeys.shared.wants = { [weak self] in
            guard let self, let i = self.islands.first(where: { $0.state.expanded }) else { return false }
            return !Island.typing(in: NSApp.keyWindow) && i.state.page != .settings
        }
        ArrowKeys.shared.step = { [weak self] d in self?.islands.first(where: { $0.state.expanded })?.stepSpace(d) }
        ArrowKeys.shared.start()
        OptionDrag.shared.start()
        Installed.loadShortcuts()
        // For testing: `-debugFocusOverlay YES` shows the focus feedback with what's running now.
        if UserDefaults.standard.bool(forKey: "debugFocusOverlay") {
            let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.prefix(6)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                FocusOverlay.show(title: "Focus. Let's go, Melcolm.", icon: "brain.head.profile", steps: [
                    .init(icon: "eye.slash.fill", tint: .orange, verb: "Hid", all: "all other apps", apps: Array(apps)),
                    .init(icon: "cup.and.saucer.fill", tint: .yellow, verb: "Keeping", all: "the screen awake"),
                    .init(icon: "timer", tint: .cyan, verb: "Started", all: "a 50 min timer")], showApps: true)
                if let m = self.focus.modes.first { self.focus.active = m.id; DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.focus.active = nil } }
                FocusDone.show("Deep Work workflow completed", icon: "brain.head.profile")
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildIslands()
        }
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)
            .sink { [weak self] _ in guard Prefs.changed("app") else { return }; self?.reloadHotkeys(); self?.rebuildIslands() }
            .store(in: &bag)
        reloadHotkeys()
        // v2.45: Keyboard Block joins the utility bar once (you can take it off in Settings ▸ Utility Bar).
        if !Prefs.bool("addedKeyboardToUtility") {
            let cur = Prefs.d.string(forKey: "utilityItems") ?? "sound,network,brightness,batteries"
            if !cur.split(separator: ",").contains("keyboard") { Prefs.d.set(cur.isEmpty ? "keyboard" : cur + ",keyboard", forKey: "utilityItems") }
            Prefs.d.set(true, forKey: "addedKeyboardToUtility")
        }
        // Only listen to the sound while music is playing and the wave is on.
        playing.$playing.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] on in
            guard let self else { return }
            on && Prefs.bool("barShowMusic") ? levels.start() : levels.stop()
        }.store(in: &bag)

        // Live activities: a short pop-up under the bar when something changes.
        playing.onTrackChange = { [weak self] title, artist in
            guard let self, Prefs.bool("liveActivities"), Prefs.bool("popSong") else { return }
            islands.forEach { $0.peek(.init(text: artist.isEmpty ? title : "\(title) · \(artist)", icon: "music.note", image: self.playing.artwork)) }
        }
        sound.onDeviceChange = { [weak self] name in
            guard let self, Prefs.bool("liveActivities"), Prefs.bool("popOutput") else { return }
            islands.forEach { $0.peek(.init(text: "Sound now on \(name)", icon: name.localizedCaseInsensitiveContains("airpods") ? "airpodspro" : "speaker.wave.2.fill")) }
        }
        timer.onFinish = { [weak self] in
            // A focus with a timer ends by itself when the time is up.
            guard Prefs.bool("liveActivities"), Prefs.bool("popTimer") else { return }
            self?.islands.forEach { $0.peek(.init(text: "Timer done", icon: "bell.fill")) }
        }
        // Charging plugged in / unplugged, and a low-battery warning at 20% and 10%.
        var lastCharging: Bool?; var warned = 100
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            guard let self, Prefs.bool("liveActivities") else { return }
            system.refreshPower()
            let c = system.charging, b = system.battery ?? 100
            if let l = lastCharging, l != c, Prefs.bool("popCharge") {
                islands.forEach { $0.peek(.init(text: c ? "Charging · \(b)%" : "On battery · \(b)%", icon: c ? "battery.100percent.bolt" : "battery.75percent")) }
            }
            lastCharging = c
            if c { warned = 100 }
            else if Prefs.bool("popBattery"), let level = [20, 10].first(where: { b <= $0 && warned > $0 }) {
                warned = level
                islands.forEach { $0.peek(.init(text: "Battery low · \(b)%", icon: "battery.25percent"), for: 5) }
            }
        }
        // Focus started / ended.
        focus.$active.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] id in
            guard let self, Prefs.bool("liveActivities"), Prefs.bool("popFocus") else { return }
            guard let m = focus.modes.first(where: { $0.id == id }) else { return }   // flows end with their own "completed" pop-up
            islands.forEach { $0.peek(.init(text: "Running \(m.name)…", icon: m.icon)) }
        }.store(in: &bag)

        // Keyboard control while a panel is open from ⌃⌥Space.
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let open = self?.islands.first(where: { $0.state.expanded }) else { return e }
            return open.handleKey(e) ? nil : e
        }
        // Scrolling over an island: left = Spaces, right = volume.
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            self?.islands.first { $0.panel.frame.contains(NSEvent.mouseLocation) }?.scrolled(e); return e
        }
        // Light polling for the bits macOS doesn't notify about.
        Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in self?.sound.refreshMic() }
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            let t0 = CACurrentMediaTime()
            playing.refresh()
            BrowserMedia.log("refresh main-thread ms=\(Int((CACurrentMediaTime() - t0) * 1000))")
            if islands.contains(where: { $0.state.expanded }) { system.refresh(); sound.refresh() }
        }
        // Fresh answers from the background AppleScript (browser tabs, Spotify, Music) update the music right away.
        BackgroundScript.onUpdate = { [weak self] in self?.playing.refresh() }
        // For testing: `--args -debugJump perm.fda` runs a Settings search jump 2 s after launch.
        if let j = UserDefaults.standard.string(forKey: "debugJump") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { SettingsJump.shared.go(j) } }
        if UserDefaults.standard.bool(forKey: "debugNotifPrefs") { DispatchQueue.global().async { NotificationsModel.dumpPrefs() } }
        playing.refresh()
        // For testing: `--args -debugPressTest YES -debugLog YES` presses Play/Pause once, then again to put it back.
        if UserDefaults.standard.bool(forKey: "debugPressTest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, let r = playing.others.first(where: { $0.url.contains("music.youtube") }) ?? playing.mainResult else { return }
                BrowserMedia.log("TEST press 1 shown=\(playing.isPlaying(r))")
                playing.toggle(r)
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                    let now = self.playing.others.first { $0.id == r.id }
                    BrowserMedia.log("TEST after 6s shown=\(now.map { self.playing.isPlaying($0) } ?? false)")
                    if let now { BrowserMedia.log("TEST press 2"); self.playing.toggle(now) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                        BrowserMedia.log("TEST end shown=\(self.playing.others.first { $0.id == r.id }.map { self.playing.isPlaying($0) } ?? false)")
                    }
                }
            }
        }
        // For testing a drag move: `--args -debugMove "<space id>:<slot or -1 for desktop>:<display uuid>"`.
        if let t = UserDefaults.standard.string(forKey: "debugMove"), let i = islands.first {
            let p = t.split(separator: ":").map(String.init)
            if p.count == 3, let id = Int(p[0]), let k = Int(p[1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    BrowserMedia.log("TEST move \(t)")
                    SpaceMover.start(space: id, to: k < 0 ? .desktop(p[2]) : .slot(p[2], k), model: i.spaces)
                }
            }
        }
        // For testing: `-debugDragPreview "<space id>:<slot>:<display uuid>"` holds a pretend drag so the slide can be seen.
        if let t = UserDefaults.standard.string(forKey: "debugDragPreview"), let i = islands.first {
            let p = t.split(separator: ":").map(String.init)
            if p.count >= 3, let id = Int(p[0]), let k = Int(p[1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let d = SpaceDragModel.shared
                    d.begin(id, model: i.spaces)
                    withAnimation(.spring(response: 0.16, dampingFraction: 0.86)) { d.offset = CGSize(width: -30, height: 4); d.target = k < 0 ? .desktop(p[2]) : .slot(p[2], k) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + (p.count < 4 ? 4 : 1.2)) { if p.count < 4 { d.target = nil }; d.end(model: i.spaces) }
                }
            }
        }
        // For testing: `-debugRenderDrag <png path>` saves a picture of the Dragging box in Settings.
        if let path = UserDefaults.standard.string(forKey: "debugRenderDrag") {
            let r = ImageRenderer(content: DragZonesCard().frame(width: 430).padding(12).background(Color(white: 0.06))
                .toggleStyle(.switch).controlSize(.small).environment(\.colorScheme, .dark))
            r.scale = 2
            if let t = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
            }
        }
        // For testing: `-debugRenderRing <png path>` saves a picture of the pointer circle with Chrome's icon.
        if let path = UserDefaults.standard.string(forKey: "debugRenderRing") {
            let m = RingModel(); m.icon = NSWorkspace.shared.icon(forFile: "/Applications/Google Chrome.app")
            let r = ImageRenderer(content: RingView(m: m).background(Color(white: 0.85))); r.scale = 2
            if let t = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
            }
        }
        // For testing: `-debugFullWindow "<pid>:<window id>"` puts that window back into full screen.
        if let t = UserDefaults.standard.string(forKey: "debugFullWindow") {
            let p = t.split(separator: ":").compactMap { Int($0) }
            if p.count == 2 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                    if let w = SpaceMover.window(pid: pid_t(p[0]), wid: CGWindowID(p[1])) { SpaceMover.setFull(w, true, pid: pid_t(p[0])) }
                    else { BrowserMedia.log("spacemove no window \(t)") }
                }
            }
        }
        // For testing: `open … --args -debugOpen Settings` opens the panel on launch (not saved).
        if let t = UserDefaults.standard.string(forKey: "debugOpen"), let i = islands.first {
            i.state.page = PanelPage.allCases.first { $0.rawValue.lowercased() == t.lowercased() } ?? .home; i.setExpanded(true)
        }
        // For testing: `-debugArrange "split|triple|quad"` arranges the front app's front window with the most recent
        // others on the main display, then writes every window's frame to /tmp/melcolm-arrange.log.
        if let v = UserDefaults.standard.string(forKey: "debugArrange").flatMap(WindowView.init(rawValue:)) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                let me = ProcessInfo.processInfo.processIdentifier
                let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
                guard let front = list.first(where: { w in
                          guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowOwnerPID as String] as? pid_t) != me,
                                let d = w[kCGWindowBounds as String] as CFTypeRef?, let r = CGRect(dictionaryRepresentation: d as! CFDictionary) else { return false }
                          return r.width > 200 && r.height > 150 }),
                      let pid = front[kCGWindowOwnerPID as String] as? pid_t, let wid = front[kCGWindowNumber as String] as? CGWindowID,
                      let ax = SpaceMover.window(pid: pid, wid: wid), !SpaceMover.isFull(ax) else {
                    try? "no normal front window".write(toFile: "/tmp/melcolm-arrange.log", atomically: true, encoding: .utf8); return }
                let sc = NSScreen.screens[0], h = sc.frame.height
                let vis = CGRect(x: sc.visibleFrame.minX, y: h - sc.visibleFrame.maxY, width: sc.visibleFrame.width, height: sc.visibleFrame.height)
                v.arrange(pid: pid, wid: wid, visible: vis, display: CGRect(x: sc.frame.minX, y: 0, width: sc.frame.width, height: h))
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let after = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
                    let out = after.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }.prefix(6).map { w in
                        "\(w[kCGWindowOwnerName as String] ?? "") \(w[kCGWindowNumber as String] ?? 0) \(w[kCGWindowBounds as String] ?? "")" }
                    try? ("front=\(wid) visible=\(vis)\n" + out.joined(separator: "\n")).write(toFile: "/tmp/melcolm-arrange.log", atomically: true, encoding: .utf8)
                }
            }
        }
        // For testing: `-debugMoveWindow "pid:wid:x:y"` moves one window (top-left screen coords).
        if let t = UserDefaults.standard.string(forKey: "debugMoveWindow") {
            let p = t.split(separator: ":").compactMap { Int($0) }
            if p.count == 4, let w = SpaceMover.window(pid: pid_t(p[0]), wid: CGWindowID(p[1])) {
                var o = CGPoint(x: p[2], y: p[3])
                if let v = AXValueCreate(.cgPoint, &o) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
            }
        }
        // For testing: `-debugKeyBlockTest YES` turns Keyboard Block on, sends K three times (one pop-up expected),
        // turns it off after 3 s and writes the result to /tmp/melcolm-keyblock.log.
        if UserDefaults.standard.bool(forKey: "debugKeyBlockTest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                KeyBlock.shared.set(true)
                for k in 0..<3 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + Double(k) * 0.2) {
                    for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 40, keyDown: down)?.post(tap: .cghidEventTap) }
                } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let n = KeyBlock.shared.blockedCount
                    KeyBlock.shared.set(false)
                    try? "blocked=\(n) offAfter=\(!KeyBlock.shared.on)".write(toFile: "/tmp/melcolm-keyblock.log", atomically: true, encoding: .utf8)
                }
            }
        }
        // For testing: `-debugNewSpace "<app name>"` makes that app's front window a New Space on the main display,
        // exactly like dropping it on the top-middle spot.
        if let name = UserDefaults.standard.string(forKey: "debugNewSpace"),
           let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) {
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                let ax = AXUIElementCreateApplication(app.processIdentifier); var v: CFTypeRef?
                AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &v)
                guard let w = (v as? [AXUIElement])?.first else { BrowserMedia.log("newspace no window"); return }
                var wid: CGWindowID = 0; _ = axWindowID(w, &wid)
                let uuid = DispatchQueue.main.sync { SpacesModel.uuid(of: NSScreen.screens[0]) } ?? ""
                BrowserMedia.log("TEST newspace pid=\(app.processIdentifier) wid=\(wid) uuid=\(uuid)")
                SpaceMover.move(pid: app.processIdentifier, wid: wid, display: uuid, index: 999)
            }
        }
        // For testing: `-debugClickSpaces "1,2,0"` clicks those Spaces' icons on the bar (this display, 0 = first),
        // one every 2.5 s, and logs where macOS really ended up.
        if let list = UserDefaults.standard.string(forKey: "debugClickSpaces"), let i = islands.first {
            for (k, n) in list.split(separator: ",").compactMap({ Int($0) }).enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(k) * 2.5) {
                    let m = i.spaces; m.refresh()
                    guard let g = m.displays.first(where: { $0.spaces.contains { s in s.id == m.currentID } }) ?? m.displays.last,
                          g.spaces.indices.contains(n) else { return }
                    let sp = g.spaces[n]
                    if let app = m.apps[sp.id]?.first { m.focus(app, on: sp) } else { m.switchTo(sp) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                        m.refresh()
                        BrowserMedia.log("clicktest wanted \(n) (\(sp.id) \(m.apps[sp.id]?.first?.name ?? "desktop")) now=\(g.spaces.firstIndex { $0.id == m.currentID } ?? -1) front=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "")")
                    }
                }
            }
        }
        // For testing: `-debugSettingsTiming YES` opens Settings, visits every tab twice and writes how long each
        // took to lay out and draw to /tmp/melcolm-settings-timing.log.
        if UserDefaults.standard.bool(forKey: "debugSettingsTiming"), let i = islands.first {
            i.state.page = .settings; i.setExpanded(true)
            let pages = SettingsTab.Page.allCases + SettingsTab.Page.allCases
            var out = ""
            for (k, p) in pages.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(k) * 0.6) {
                    let t0 = CACurrentMediaTime()
                    Prefs.d.set(p.rawValue, forKey: "settingsPage")
                    i.panel.contentView?.layoutSubtreeIfNeeded(); i.panel.contentView?.display()
                    out += "\(p.rawValue): \(Int((CACurrentMediaTime() - t0) * 1000)) ms\n"
                    if k == pages.count - 1 {
                        let c0 = CACurrentMediaTime(); self.reloadHotkeys(); self.rebuildIslands()
                        for isl in self.islands { isl.relayout() }
                        out += "old cascade per click (hotkeys + bar re-measure): \(Int((CACurrentMediaTime() - c0) * 1000)) ms\n"
                        let f0 = CACurrentMediaTime(); _ = Prefs.changed("probe")
                        out += "new check per click: \(Int((CACurrentMediaTime() - f0) * 1000)) ms\n"
                        try? out.write(toFile: "/tmp/melcolm-settings-timing.log", atomically: true, encoding: .utf8)
                    }
                }
            }
        }
        // For testing: `-debugClicks "x,y;x,y"` (screen points, top-left origin) clicks inside the panel
        // itself, one every 0.9 s, and writes what Settings page is showing after each to /tmp/melcolm-clicks.log.
        if let list = UserDefaults.standard.string(forKey: "debugClicks"), let i = islands.first {
            let pts = list.split(separator: ";").compactMap { s -> CGPoint? in
                let v = s.split(separator: ",").compactMap { Double($0) }; return v.count == 2 ? CGPoint(x: v[0], y: v[1]) : nil }
            let logURL = URL(fileURLWithPath: "/tmp/melcolm-clicks.log"); try? "".write(to: logURL, atomically: true, encoding: .utf8)
            for (k, p) in pts.enumerated() {
                let delay: Double = 1.5 + Double(k) * 0.9
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.debugClick(i, p, logURL) }
            }
        }
    }

    private func debugClick(_ i: Island, _ p: CGPoint, _ logURL: URL) {
        let w: NSPanel = i.panel
        let top: CGFloat = NSScreen.screens[0].frame.maxY
        let local = NSPoint(x: p.x - w.frame.minX, y: top - p.y - w.frame.minY)
        let now: TimeInterval = ProcessInfo.processInfo.systemUptime
        for t: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
            if let e = NSEvent.mouseEvent(with: t, location: local, modifierFlags: [], timestamp: now, windowNumber: w.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { w.sendEvent(e) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let pg: String = UserDefaults.standard.string(forKey: "settingsPage") ?? "-"
            let line: String = "\(Int(p.x)),\(Int(p.y)) page=\(pg) open=\(i.state.expanded)\n"
            if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        }
    }

    /// One island on the main display, or one on every display if that setting is on.
    func rebuildIslands() {
        let wanted = Prefs.bool("allDisplays") ? NSScreen.screens : Array(NSScreen.screens.prefix(1))
        let ids = wanted.map(Island.id(of:))
        islands.filter { !ids.contains($0.screenID) }.forEach { $0.close() }
        islands.removeAll { !ids.contains($0.screenID) }
        for s in wanted where !islands.contains(where: { $0.screenID == Island.id(of: s) }) {
            islands.append(Island(screen: s, app: self))
        }
        islands.forEach { $0.measureScreen(); $0.relayout() }
        BrowserMedia.log("islands=\(islands.count) frames=\(islands.map { $0.panel.frame }) visible=\(islands.map { $0.panel.isVisible }) screens=\(NSScreen.screens.map { $0.frame })")
    }

    func closeOthers(except keep: Island) { islands.filter { $0 !== keep && $0.state.expanded }.forEach { $0.setExpanded(false) } }

    /// The island on the screen the mouse is on (for ⌃⌥ shortcuts).
    var activeIsland: Island? {
        let m = NSEvent.mouseLocation
        return islands.first { $0.screen?.frame.contains(m) == true } ?? islands.first
    }

    func reloadHotkeys() {
        DoubleTap.shared.commandIDs = Hotkeys.changeable.map(\.id)
        DoubleTap.shared.start()
        // Master Rule: while typing in one of our text boxes, only the open/close hotkey works.
        let g = { (f: @escaping () -> Void) -> () -> Void in { if !Island.typing(in: NSApp.keyWindow) { f() } } }
        Hotkeys.reload(actions: [
            "toggle": { [weak self] in self?.activeIsland?.toggle() },
            "play": g { [weak self] in self?.playing.playPause() },
            "next": g { [weak self] in self?.playing.next() },
            "prev": g { [weak self] in self?.playing.previous() },
            "volUp": g { [weak self] in self?.sound.nudge(0.06) },
            "volDown": g { [weak self] in self?.sound.nudge(-0.06) },
            "mute": g { [weak self] in self?.sound.toggleMute() },
            "settings": { [weak self] in
                guard let i = self?.activeIsland else { return }
                // Same key opens AND closes Settings: if Settings is already showing, close the island.
                if i.state.expanded && i.state.page == .settings { i.setExpanded(false); return }
                i.state.page = .settings; if !i.state.expanded { i.setExpanded(true) }
            },
        ])
    }
}

/// One island on one display. Sound, music, timer and status are shared; Spaces are per display.
final class Island: NSObject {
    let screenID: CGDirectDisplayID
    let state = IslandState()
    let spaces: SpacesModel
    unowned let app: AppDelegate
    var sound: SoundModel { app.sound }
    var playing: NowPlayingModel { app.playing }
    var timer: TimerModel { app.timer }
    var system: SystemModel { app.system }
    var panel: IslandPanel!
    var clickMonitor: Any?

    var screenBar: CGFloat = 24
    var openedByHover = false { didSet { state.byHover = openedByHover } }
    var hovering = false
    var scrollAccum: CGFloat = 0
    var lastScrollSwitch = Date.distantPast
    var swipeUsed = false          // a trackpad swipe moves exactly one Space, however long it glides
    var lastScrollEvent = Date.distantPast
    var bag = Set<AnyCancellable>()

    static var expandedSize: CGSize { AppDelegate.expandedSize }
    var peekToken = 0
    var hoverPeek = false
    var hoverWatch: Timer?
    var previousApp: NSRunningApplication?
    var closeToken = 0

    var screen: NSScreen? { NSScreen.screens.first { Island.id(of: $0) == screenID } }
    static func id(of s: NSScreen) -> CGDirectDisplayID { (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0 }

    private var spaceBag = Set<AnyCancellable>()
    init(screen: NSScreen, app: AppDelegate) {
        let sid = Island.id(of: screen)
        screenID = sid
        self.app = app
        state.displayID = sid
        spaces = SpacesModel(screen: { NSScreen.screens.first { Island.id(of: $0) == sid } })
        super.init()
        // Which Space you're on, after a switch.
        spaces.$currentID.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] (id: Int) in
            guard let self, Prefs.bool("liveActivities"), Prefs.bool("popSpace"),
                  let s = spaces.spaces.first(where: { $0.id == id }) else { return }
            let name = spaces.apps[id]?.first?.name
            peek(.init(text: s.isFullscreen ? (name ?? "Full screen") : "Desktop \(s.number)", icon: "square.on.square"), for: 1.2)
        }.store(in: &spaceBag)
        panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar + 1
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        let root = IslandView(toggle: { [weak self] in self?.toggle() },
                              hover: { [weak self] in self?.hover($0) },
                              openPage: { [weak self] p in
                                  guard let self else { return }
                                  state.page = p
                                  if !state.expanded { setExpanded(true) }
                              })
            .environmentObject(state).environmentObject(spaces).environmentObject(app.sound)
            .environmentObject(app.playing).environmentObject(app.timer).environmentObject(app.system).environmentObject(app.levels).environmentObject(app.batteries).environmentObject(app.network).environmentObject(app.focus)
        panel.contentView = FirstClickHostingView(rootView: root)
        // When the window grows for the hover bar, keep what's already drawn pinned to the top
        // and redraw during the resize, so the top bar never drops down and springs back.
        panel.contentView?.wantsLayer = true
        panel.contentView?.layerContentsPlacement = .top
        panel.contentView?.layerContentsRedrawPolicy = .duringViewResize
        measureScreen()
        relayout()
        panel.orderFrontRegardless()
        Publishers.MergeMany(
            spaces.objectWillChange.map { _ in "spaces" }.eraseToAnyPublisher(),
            // The bar only changes size when the timer or music turns on or off, not on every tick of
            // either (that re-measured the bar ~8 times a second and made everything stutter).
            app.timer.objectWillChange.receive(on: RunLoop.main).map { [weak self] _ in self?.timer.isActive ?? false }
                .removeDuplicates().map { _ in "timer" }.eraseToAnyPublisher(),
            app.playing.objectWillChange.receive(on: RunLoop.main).map { [weak self] _ in "\(self?.playing.playing ?? false)|\(self?.playing.title ?? "")|\(self?.playing.hoverCards.count ?? 0)" }
                .removeDuplicates().map { _ in "playing" }.eraseToAnyPublisher(),
            app.sound.$micInUse.removeDuplicates().map { _ in "mic" }.eraseToAnyPublisher(),
            app.focus.$active.removeDuplicates().map { _ in "focus" }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in "defaults" }.eraseToAnyPublisher()
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] why in
            guard let self else { return }
            if why == "defaults", !Prefs.changed("island-\(screenID)") { return }
            // Another player started or stopped while the hover bar is showing: add or remove its row.
            if why == "playing", hoverPeek, state.peek?.kind == .media {
                let n = max(1, playing.hoverCards.count)
                if state.peek?.rows != n { state.peek?.rows = n }
            }
            relayout()
        }
        .store(in: &bag)
        NotificationCenter.default.publisher(for: .melcolmClosePanel)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, state.expanded else { return }
                setExpanded(false)
            }
            .store(in: &bag)
        // Master rule: opening anything outside (a link, an app, the artwork) closes the panel.
        NotificationCenter.default.publisher(for: .melcolmOpenedOutside)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if state.expanded { setExpanded(false, restoreFocus: false) }
                if state.peek != nil { endPeek() }
            }
            .store(in: &bag)
        // Always on every Space: macOS sometimes leaves an all-Spaces window off a newly made
        // full-screen / Split View Space (Claude, Premiere…). Re-show it on each switch and check every second.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .merge(with: Timer.publish(every: 1, on: .main, in: .common).autoconnect().map { _ in Notification(name: .init("tick")) })
            .receive(on: RunLoop.main)
            .sink { [weak self] n in
                guard let self, let p = panel else { return }
                // Only step in when the bar is really missing. Re-applying the window settings or
                // re-ordering it on every swipe made it blink out and back in.
                let isTick = n.name.rawValue == "tick"
                let missing = { (p: NSPanel) in !p.isOnActiveSpace || !p.isVisible }
                let fix = { [weak p] in
                    guard let p, missing(p) else { return }
                    // Mid-switch macOS briefly says the bar is off this Space; only act if it is still gone a moment later.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak p] in
                        guard let p, missing(p) else { return }
                        let all: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
                        if p.collectionBehavior != all { p.collectionBehavior = all }
                        p.orderFrontRegardless()
                    }
                }
                if isTick { fix() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: fix) }
            }
            .store(in: &bag)
        // Menus are built a moment after an app comes forward; look again then.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .delay(for: .milliseconds(350), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.relayout(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.relayout() } }
            .store(in: &bag)
    }

    func close() { setExpanded(false); panel.orderOut(nil); bag.removeAll() }

    func measureScreen() {
        guard let screen else { return }
        let top = screen.safeAreaInsets.top
        if top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            state.notchWidth = screen.frame.width - l.width - r.width
            screenBar = top
        } else {
            state.notchWidth = 0
            screenBar = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
        }
    }

    /// Sizes the collapsed island to fit the Spaces strip and the live bits on the right.
    var icon: CGFloat = 20
    var barH: CGFloat { Prefs.d.string(forKey: "heightMode") == "custom" ? CGFloat(Prefs.d.double(forKey: "customHeight")) : screenBar }

    /// Width of the song name beside the music note (capped, it's cut off with … past that).
    static func titleWidth(_ t: String, cap: CGFloat = 120) -> CGFloat {
        guard !t.isEmpty, cap >= 30 else { return 0 }
        return min(cap, ceil((t as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .bold)]).width)) + 6
    }

    func relayout() {
        state.iconSize = Layout.icon(forBar: barH)
        let ic = Layout.icon(forBar: barH)
        func statusWidth(_ cap: CGFloat) -> CGFloat {
            var status: CGFloat = 40 + 12                                       // arrow + divider
            switch BarActivity.current(timerOn: timer.isActive, musicOn: playing.playing) {
            case .timer: status += 92
            case .music: status += 44                                         // just the song's icon
            case .clock: status += 78
            case nil: status -= 12
            }
            if app.sound.micInUse { status += 30 }                                  // microphone icon
            if app.focus.active != nil { status += 136 }                            // running focus workflow
            return status
        }
        var cap: CGFloat = 120
        var status = statusWidth(cap)
        let h = Prefs.d.string(forKey: "heightMode") == "custom" ? CGFloat(Prefs.d.double(forKey: "customHeight")) : screenBar
        icon = Layout.icon(forBar: h)
        let groups = spaces.displays.map { Layout.groupWidth($0, icon: ic, m: spaces) }
        var flipped = false
        func strip(_ g: ArraySlice<CGFloat>) -> CGFloat { g.reduce(0, +) + CGFloat(max(0, g.count - 1)) * Layout.chipGap }
        if state.notchWidth > 0, let screen {
            // Display 1 left of the notch, the others right of it; each side is as wide as its own content.
            func wings(_ k: Int) -> (CGFloat, CGFloat) {
                let l = k > 0 ? 24 + strip(groups.prefix(k)) + 18 : 16
                let rest = groups.dropFirst(k)
                let r = 18 + (rest.isEmpty ? 0 : strip(rest) + 8) + status + 24
                // Each side is only as wide as what it holds: no empty black space, and a side with
                // nothing on it stays slim so it never reaches over the app's menus (File, Edit, View…).
                return (l, r)
            }
            var k = groups.isEmpty ? 0 : 1
            var blocked = false
            // If the front app's menus would run under the left side, every display goes right instead.
            if k > 0,
               let menuEnd = MenuBar.rightEdge(on: screen),
               screen.frame.midX - state.notchWidth / 2 - wings(k).0 < menuEnd + 6 { k = 0; blocked = true }
            var (l, r) = wings(k)
            // Never reach over the front app's menus on the left or the status icons (Wi-Fi, clock…) on the right:
            // the song name gets shorter until the bar fits.
            let room = MenuBar.room(on: screen, halfGap: state.notchWidth / 2)
            if let room, r > room {
                cap = max(0, cap - (r - room)); status = statusWidth(cap); (l, r) = wings(k)
            }
            if state.titleCap != cap { state.titleCap = cap }
            // Moving the displays across the notch glides instead of jumping.
            flipped = state.leftDisplays != k || state.menusInTheWay != blocked
            withAnimation(flipped ? .easeInOut(duration: 0.28) : nil) {
                if state.menusInTheWay != blocked { state.menusInTheWay = blocked }
                if state.leftDisplays != k { state.leftDisplays = k }
                set(&state.leftWing, l); set(&state.rightWing, r)
            }
        } else {
            if state.leftDisplays != groups.count { state.leftDisplays = groups.count }
            // No notch: the bar is centred; keep each half clear of the menus and the status icons.
            if let screen, let room = MenuBar.room(on: screen, halfGap: 0) {
                let half = (24 + strip(groups[...]) + 18 + 24 + status + 18) / 2
                if half > room { cap = max(0, cap - 2 * (half - room)); status = statusWidth(cap) }
            }
            if state.titleCap != cap { state.titleCap = cap }
            set(&state.leftWing, 24 + strip(groups[...]) + 18); set(&state.rightWing, 24 + status + 18)
        }
        set(&state.barHeight, h)
        let minPeek: CGFloat = state.peek?.kind == .text || state.peek == nil ? 300 : state.peek?.kind == .drop ? 400 : 360
        let baseW = state.collapsedWidth + state.notchWidth
        // Give the hover bar room to breathe, without moving the top bar.
        set(&state.peekExtra, state.peek != nil && baseW < minPeek ? (minPeek - baseW) / 2 : 0)
        let f = frame(expanded: state.expanded)
        if !state.expanded, f != panel.frame, flipped {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.28; c.allowsImplicitAnimation = true
                panel.animator().setFrame(f, display: true)
            }
        } else if !state.expanded, f != panel.frame {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0; c.allowsImplicitAnimation = false
                panel.setFrame(f, display: false)
                panel.contentView?.layoutSubtreeIfNeeded()
                panel.displayIfNeeded()
            }
        } else if state.expanded, f != panel.frame {
            // The bar grew/shrank while the panel is open (e.g. the stopwatch started): follow it smoothly.
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.22; c.allowsImplicitAnimation = true
                panel.animator().setFrame(f, display: true)
            }
        }
    }

    private func set(_ v: inout CGFloat, _ n: CGFloat) { if abs(v - n) > 0.5 { v = n } }

    func frame(expanded: Bool) -> NSRect {
        guard let screen else { return .zero }
        let size = expanded
            ? CGSize(width: state.expandedWidth, height: AppDelegate.expandedSize.height)
            : CGSize(width: state.collapsedWidth + state.notchWidth + 2 * state.peekExtra,
                     height: state.barHeight + (state.peek?.height ?? 0))
        // Centred on every screen; on a notched screen it straddles the notch.
        // Collapsed on a notched screen, each side is only as wide as its content.
        var x = !expanded && state.notchWidth > 0
            ? screen.frame.midX - state.notchWidth / 2 - state.leftWing - state.peekExtra
            : screen.frame.midX - size.width / 2
        // Open with menus in the way: the left edge stays at the notch, so no menu is ever covered.
        if expanded, state.menusInTheWay, state.notchWidth > 0 { x = screen.frame.midX - state.notchWidth / 2 - state.leftWing }
        x = min(x, screen.frame.maxX - size.width)
        return NSRect(x: x.rounded(), y: screen.frame.maxY - size.height, width: size.width.rounded(), height: size.height)
    }

    func toggle() {
        openedByHover = false
        let opening = !state.expanded
        setExpanded(opening)
        if opening { app.closeOthers(except: self); previousApp = NSWorkspace.shared.frontmostApplication; panel.makeKey() }
    }

    /// Shows a short pop-up under the bar. `for: 0` keeps it until hover ends.
    func peek(_ p: IslandState.Peek, for seconds: Double = 3) {
        guard !state.expanded else { return }
        // A song change or volume pop-up must not replace the hover bar you are using (that swallowed your click).
        if seconds > 0, hoverPeek, let k = state.peek?.kind, k != .text { return }
        peekToken += 1; let token = peekToken
        state.peek = p
        quickPeekLayout()
        withAnimation(.spring(response: 0.11, dampingFraction: 1)) { objectWillChangeIsland() }
        guard seconds > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, peekToken == token, !hoverPeek else { return }
            endPeek()
        }
    }

    /// Just the window size for a pop-up (no menu-bar reading or Space measuring), so the hover bar appears at once.
    private func quickPeekLayout() {
        let minPeek: CGFloat = state.peek?.kind == .text || state.peek == nil ? 300 : state.peek?.kind == .drop ? 400 : 360
        let baseW = state.collapsedWidth + state.notchWidth
        set(&state.peekExtra, state.peek != nil && baseW < minPeek ? (minPeek - baseW) / 2 : 0)
        let f = frame(expanded: false)
        if f != panel.frame {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0; c.allowsImplicitAnimation = false
                panel.setFrame(f, display: true)
            }
        }
    }

    func endPeek() {
        guard state.peek != nil else { return }
        withAnimation(.spring(response: 0.2, dampingFraction: 0.92)) { state.peek = nil }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.relayout() }
    }

    private func objectWillChangeIsland() { state.objectWillChange.send() }

    /// What the island says when you rest the mouse on it.
    var summary: IslandState.Peek {
        if timer.isActive { return .init(text: "\(timer.mode.rawValue) · \(timer.display)", icon: "timer") }
        if !playing.title.isEmpty { return .init(text: "\(playing.title) · \(playing.artist)", icon: "music.note", image: playing.artwork) }
        system.refreshPower()
        DispatchQueue.main.async { [weak self] in self?.system.refresh() }   // Wi-Fi / Bluetooth / brightness reads are slow: not before the bar shows
        let b = system.battery.map { "Battery \($0)%" } ?? "Power adapter"
        return .init(text: "\(b) · \(sound.outputName)", icon: system.charging ? "battery.100percent.bolt" : "battery.75percent")
    }

    /// What the hover bar shows, chosen in Settings ▸ Hover bar.
    var hoverBar: IslandState.Peek {
        var mode = Prefs.d.string(forKey: "hoverBarMode") ?? "smart"
        // Smart: music controls while a song plays, otherwise the one-line summary.
        if mode == "smart" { mode = playing.anyPlaying && !timer.isActive ? "media" : "summary" }
        switch mode {
        case "volumeBrightness": return .init(text: "", icon: "", kind: .volumeBrightness)
        case "shortcuts": return .init(text: "", icon: "", kind: .shortcuts)
        case "media": return .init(text: "", icon: "", kind: .media, rows: playing.hoverCards.count)
        default: return summary
        }
    }

    /// Arrow keys change Space. Landing on a full-screen app hands the keyboard to that app, so the bar takes it back
    /// once macOS has finished switching; that is what lets you keep pressing.
    func stepSpace(_ delta: Int) {
        spaces.step(delta, wrap: true)
        for t in [0.12, 0.4, 0.9] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
            guard let self, state.expanded, !panel.isKeyWindow else { return }
            panel.makeKey()
        } }
    }

    func handleKey(_ e: NSEvent) -> Bool {
        // MASTER RULE: while you're typing in a text box, keys type. No shortcut fires (space doesn't
        // play music, numbers don't switch Spaces). Only the open/close hotkey still works (it's global).
        if Hotkeys.paused { return false }
        if Self.typing(in: e.window ?? panel) { return false }
        switch e.keyCode {
        case 53:   // esc: close a utility pop-up, then go back, then close
            if !(Prefs.d.string(forKey: "utilityOpen") ?? "").isEmpty { Prefs.d.set("", forKey: "utilityOpen") }
            else if state.page != .home { state.page = .home } else { setExpanded(false) }
            return true
        case 49: playing.playPause(); return true                       // space
        case 126: sound.nudge(0.06); return true                        // up
        case 125: sound.nudge(-0.06); return true                       // down
        case 123: stepSpace(-1); return true                          // left
        case 124: stepSpace(1); return true                           // right (← and → are fixed: Next / Previous Space)
        default:
            if e.charactersIgnoringModifiers == "," { state.page = state.page == .settings ? .home : .settings; return true }
            return false
        }
    }

    /// True when the keyboard is in a text box (a text field's editor or any text view).
    static func typing(in w: NSWindow?) -> Bool {
        guard let r = w?.firstResponder else { return false }
        if let tv = r as? NSTextView { return tv.isEditable || tv.isFieldEditor }
        return r is NSTextField || r is NSSearchField
    }

    func hover(_ inside: Bool) {
        hovering = inside
        if !Prefs.bool("hoverToOpen") {
            // Hover bar: appears right away. It then stays for as long as the mouse is anywhere on it
            // (the timer checks the real mouse position, so gaps between things never close it).
            guard inside, Prefs.bool("hoverPeek"), !state.expanded, !hoverPeek else { return }
            hoverPeek = true; peek(hoverBar, for: 0)
            hoverWatch?.invalidate()
            hoverWatch = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] t in
                guard let self else { t.invalidate(); return }
                let m = NSEvent.mouseLocation
                if state.expanded || !hoverPeek { t.invalidate(); return }
                if !panel.frame.insetBy(dx: -2, dy: -2).contains(m) { t.invalidate(); hoverPeek = false; endPeek() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.1 : 0.25)) { [weak self] in
            guard let self, hovering == inside else { return }
            if inside, !state.expanded { openedByHover = true; setExpanded(true) }
            else if !inside, state.expanded, openedByHover { openedByHover = false; setExpanded(false) }
        }
    }

    func scrolled(_ e: NSEvent) {
        let mouse = NSEvent.mouseLocation
        guard panel.frame.contains(mouse) else { return }
        // Open panel: the volume bar on the right edge changes the volume.
        if state.expanded {
            if mouse.x > panel.frame.maxX - IslandState.volumeStrip, mouse.y < panel.frame.maxY - state.barHeight {
                let d = abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) ? e.scrollingDeltaY : -e.scrollingDeltaX
                sound.nudge((e.hasPreciseScrollingDeltas ? d / 300 : d / 30) * (e.isDirectionInvertedFromDevice ? 1 : -1) * -1)
            }
            return
        }
        // A volume + brightness hover bar adjusts itself when scrolled over its own row.
        if hoverPeek, state.peek?.kind == .volumeBrightness, mouse.y < panel.frame.maxY - state.barHeight {
            let d = abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) ? e.scrollingDeltaY : -e.scrollingDeltaX
            let step = (e.hasPreciseScrollingDeltas ? d / 300 : d / 30) * (e.isDirectionInvertedFromDevice ? 1 : -1) * -1
            if mouse.x > panel.frame.midX, let b = system.brightness { system.setBrightness(min(1, max(0, b + step))) } else { sound.nudge(step) }
            return
        }
        // Anywhere else on the island: scroll to change Space.
        guard Prefs.bool("scrollSwitches") else { return }
        if e.momentumPhase != [] { return }                       // ignore the glide after the fingers lift
        let now = Date()
        if now.timeIntervalSince(lastScrollEvent) > 0.3 || e.phase == .began { scrollAccum = 0; swipeUsed = false }   // every swipe starts fresh
        if e.hasPreciseScrollingDeltas, swipeUsed { lastScrollEvent = now; return }
        lastScrollEvent = now
        let d = abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) ? -e.scrollingDeltaX : -e.scrollingDeltaY
        scrollAccum += e.hasPreciseScrollingDeltas ? d : d * 40
        guard abs(scrollAccum) > 24, now.timeIntervalSince(lastScrollSwitch) > 0.22 else { return }
        spaces.step(scrollAccum > 0 ? 1 : -1)
        scrollAccum = 0; lastScrollSwitch = now
        if e.hasPreciseScrollingDeltas { swipeUsed = true }
    }

    /// `restoreFocus: false` when closing because something else was just opened (it keeps the focus).
    func setExpanded(_ open: Bool, restoreFocus: Bool = true) {
        closeToken += 1; let token = closeToken
        if open {
            state.peek = nil; hoverPeek = false; hoverWatch?.invalidate()
            panel.setFrame(frame(expanded: true), display: true)
            // Animate first; the slow refreshes (browser scan etc.) wait until the panel is already moving.
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86, blendDuration: 0.05)) { state.expanded = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, state.expanded else { return }
                sound.refresh(); system.refresh(); playing.refresh()
            }
            if let m = clickMonitor { NSEvent.removeMonitor(m) }   // never leave an old one listening
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, Prefs.bool("closeOnClickOutside"), !panel.frame.contains(NSEvent.mouseLocation) else { return }
                setExpanded(false)
            }
        } else {
            if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
            Prefs.d.set("", forKey: "utilityOpen")     // a utility pop-up never stays open behind a closed bar
            if panel.isKeyWindow { panel.resignKey(); if restoreFocus { previousApp?.activate() }; previousApp = nil }
            // The same motion as opening, in reverse: the panel shrinks back up into the notch.
            // The page only resets to Home once it is out of sight, so nothing swaps while it closes.
            withAnimation(.spring(response: 0.26, dampingFraction: 0.95)) { state.expanded = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
                guard let self, !state.expanded, closeToken == token else { return }
                state.page = .home
                panel.setFrame(frame(expanded: false), display: true)
            }
        }
    }
}

enum LaunchAtLogin {
    /// Asking macOS is slow (it showed up as lag on Settings ▸ General), so the answer is kept.
    private static var cached: Bool?
    static var isOn: Bool { if let c = cached { return c }; let v = SMAppService.mainApp.status == .enabled; cached = v; return v }
    static func set(_ on: Bool) {
        try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        cached = SMAppService.mainApp.status == .enabled
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

/// Where the front app's menus end, read through Accessibility (only on the menu-bar screen).
extension MenuBar {
    private static var statusCache: (x: CGFloat?, at: Date)?
    /// Left edge of the leftmost status icon (Wi-Fi, clock, Control Centre…) on a screen. Window geometry only, so no permission is needed.
    static func statusLeft(on screen: NSScreen) -> CGFloat? {
        if let c = statusCache, Date().timeIntervalSince(c.at) < 1 { return c.x }
        let me = ProcessInfo.processInfo.processIdentifier
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
        var best: CGFloat?
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 25, (w[kCGWindowOwnerPID as String] as? Int32) != me,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let width = b["Width"], let h = b["Height"], width > 0, width < 400, h < 60,
                  x > screen.frame.midX, x < screen.frame.maxX else { continue }
            best = min(best ?? x, x)
        }
        statusCache = (best, Date())
        return best
    }
    /// How far the closed bar may reach from the centre (past `halfGap`, the notch) before it touches the menus on the
    /// left or the status icons on the right. nil when neither is known.
    static func room(on screen: NSScreen, halfGap: CGFloat) -> CGFloat? {
        var room: CGFloat?
        if let m = rightEdge(on: screen) { room = screen.frame.midX - halfGap - (m + 6) }
        if let s = statusLeft(on: screen) { room = min(room ?? .infinity, s - 6 - (screen.frame.midX + halfGap)) }
        return room.map { max(60, $0) }
    }
}

/// How far the front app's menus (File, Edit, View…) reach on a given screen, read through Accessibility.
/// Menus sit at the same distance from each screen's left edge, so one reading works for every display.
enum MenuBar {
    private static var cache: (pid: pid_t, reach: CGFloat?, at: Date)?
    static func rightEdge(on screen: NSScreen) -> CGFloat? {
        let pid = (NSWorkspace.shared.menuBarOwningApplication ?? NSWorkspace.shared.frontmostApplication)?.processIdentifier ?? 0
        let reach: CGFloat?
        if let c = cache, c.pid == pid, Date().timeIntervalSince(c.at) < 2 { reach = c.reach }
        else {
            // A read that fails (the app is busy) keeps the last answer for this app, so the bar doesn't flip back and forth.
            reach = read() ?? (cache?.pid == pid ? cache?.reach : nil)
            cache = (pid, reach, Date())
        }
        return reach.map { screen.frame.minX + $0 }
    }
    /// The right end of the last menu, measured from the left edge of the screen it is on.
    private static func read() -> CGFloat? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.menuBarOwningApplication ?? NSWorkspace.shared.frontmostApplication else { return nil }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax, 0.15)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXMenuBarAttribute as CFString, &bar) == .success, let bar else { return nil }
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &kids) == .success,
              let items = kids as? [AXUIElement] else { return nil }
        var lo: CGFloat?, hi: CGFloat?
        for i in items {
            var pv: CFTypeRef?, sv: CFTypeRef?
            guard AXUIElementCopyAttributeValue(i, kAXPositionAttribute as CFString, &pv) == .success,
                  AXUIElementCopyAttributeValue(i, kAXSizeAttribute as CFString, &sv) == .success else { continue }
            var p = CGPoint.zero, sz = CGSize.zero
            AXValueGetValue(pv as! AXValue, .cgPoint, &p); AXValueGetValue(sv as! AXValue, .cgSize, &sz)
            guard sz.width > 0, sz.height > 0 else { continue }
            lo = min(lo ?? p.x, p.x); hi = max(hi ?? 0, p.x + sz.width)
        }
        guard let lo, let hi else { return nil }
        let host = NSScreen.screens.first { lo >= $0.frame.minX && lo < $0.frame.maxX } ?? NSScreen.screens[0]
        return hi - host.frame.minX
    }
}
