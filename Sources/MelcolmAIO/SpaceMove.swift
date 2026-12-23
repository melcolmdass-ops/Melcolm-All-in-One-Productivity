import AppKit
import SwiftUI

@_silgen_name("_CGSDefaultConnection") private func moveConn() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") private func moveDisplaySpaces(_ conn: Int32) -> Unmanaged<CFArray>?
@_silgen_name("_AXUIElementGetWindow") func axWindowID(_ e: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

// MARK: - Dragging full-screen apps on the bar

/// Where a dragged app would land.
enum SpaceDrop: Equatable {
    case desktop(String)          // a display's number: leave full screen, go onto that desktop
    case slot(String, Int)        // a display, and the position among its full-screen apps
}

/// The drag in progress. Cell frames are kept here (not published) so the drop spot can be worked out.
final class SpaceDragModel: ObservableObject {
    static let shared = SpaceDragModel()
    @Published var dragging: Int?            // space id being dragged
    @Published var offset: CGSize = .zero
    @Published var target: SpaceDrop?
    var frames: [String: CGRect] = [:]       // "box-<display>", "num-<display>", "app-<space id>"
    var home: [String: CGRect] = [:]         // where everything sat when the drag began (cells slide, these don't)
    var source: String?                      // the display the app is dragged from
    var gap: CGFloat = 0                     // room the dragged app takes up
    /// The drop slot opens wider than the app itself, so it is easy to see and to hit.
    static let slotExtra: CGFloat = 34
    var slotW: CGFloat { gap + Self.slotExtra }
    var grab: CGFloat = 0                    // where on the icon you grabbed it: pointer x minus the icon's centre x
    var droppedAt = Date.distantPast         // a drop isn't also a click

    /// Each bar (one per display) keeps its own cell frames, keyed "<bar display id>:<key>".
    var bar: CGDirectDisplayID = 0
    /// The bar window's left edge on screen. The hint can widen the window once at the start of a drag, which moves the
    /// bar's contents in window coordinates; the shift is measured from the window itself (it never depends on the boxes).
    var windowMinX: (CGDirectDisplayID) -> CGFloat = { _ in 0 }
    private var homeMinX: CGFloat = 0
    /// While true, displays with no apps keep their drop area open. `armed` turns hit-testing on once the bar has
    /// opened them and the frames have been measured again (about 0.2s), so the spots match what is on screen.
    var reserve = false
    private var armed = true
    /// Shows (text) or clears (nil) a plain-words hint under the bar the drag is on.
    var onHint: (CGDirectDisplayID, String?) -> Void = { _, _ in }
    private func hint(_ t: SpaceDrop?, _ m: SpacesModel) {
        guard let id = dragging else { onHint(bar, nil); return }
        // ONE steady hint for the whole drag. Changing the text on every target change made the banner under the bar
        // (and so the bar's window) resize in the middle of the drag, which shook everything the pointer was over.
        // The bar itself now shows where the app will land.
        _ = t
        if lastHintDragging != id { lastHintDragging = id; onHint(bar, "Drop on a Desktop number, or between apps on the bar") }
    }
    private var lastHintDragging: Int?
    func f(_ k: String) -> CGRect? { frames["\(bar):\(k)"] }
    func h(_ k: String) -> CGRect? { home["\(bar):\(k)"] }

    func begin(_ id: Int, model m: SpacesModel, bar b: CGDirectDisplayID = 0, at start: CGPoint? = nil) {
        guard dragging != id else { return }
        bar = b
        home = frames
        homeMinX = windowMinX(b)
        grab = (start?.x).map { $0 - (home["\(b):app-\(id)"]?.midX ?? $0) } ?? 0
        source = m.displays.first { g in g.spaces.contains { $0.id == id } }?.id
        gap = (f("app-\(id)")?.width ?? 30) + 2
        reserve = true; armed = false
        dragging = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.dragging == id else { return }
            self.home = self.frames; self.homeMinX = self.windowMinX(b); self.armed = true
        }
        NSCursor.closedHand.push()
        hint(nil, m)
    }

    /// How far a cell slides so the dragged app has room where it would land.
    func shift(_ s: SpaceItem, in g: DisplayGroup) -> CGFloat {
        guard let id = dragging, s.id != id else { return 0 }
        var x: CGFloat = 0
        let fulls = Layout.fullscreens(g)
        // Close the hole the dragged app left behind.
        if g.id == source, let a = fulls.firstIndex(where: { $0.id == id }), let b = fulls.firstIndex(of: s), b > a { x -= gap }
        // Open a hole where it will land.
        if case .slot(let d, let k)? = target, d == g.id, let j = fulls.filter({ $0.id != id }).firstIndex(of: s), j >= k { x += slotW }
        return x
    }
    /// Extra width the number cell opens to while a dragged app hovers it ("Desktop view" drop spot).
    static let desktopExtra: CGFloat = 56
    static func display(of t: SpaceDrop) -> String { switch t { case .desktop(let d): d; case .slot(let d, _): d } }
    /// True while the dragged app hovers a Space number.
    var overNumber: Bool { if case .desktop? = target { return true }; return false }
    /// How much wider (or narrower) a display's box looks while an app is dragged in (or out of) it.
    func grow(_ g: DisplayGroup) -> CGFloat {
        guard dragging != nil else { return 0 }
        var x: CGFloat = 0
        if g.id == source { x -= gap }
        // Every display with no apps opens its drop area for the whole drag (nothing closes), not only when the pointer is on it.
        let empty = !Layout.fullscreens(g).contains { $0.id != dragging }
        if reserve && empty { x += slotW }
        else if case .slot(let d, _)? = target, d == g.id { x += slotW }
        if case .desktop(let d)? = target, d == g.id { x += Self.desktopExtra }
        return x
    }

    /// Works out the drop spot under the pointer (x only: the bar is one row).
    func update(_ p: CGPoint, offset o: CGSize, model m: SpacesModel) {
        // The icon stays exactly under the pointer, wherever you grabbed it. The bar's layout moves while you drag
        // (displays push aside, the banner widens the window), so the icon's real position is read back every move
        // instead of trusting the raw drag distance.
        let rawP = p
        var o = o
        if let id = dragging, let cur = f("app-\(id)") {
            let natural = cur.midX                         // measured WITHOUT the drag offset, so no feedback loop
            o.width = (rawP.x - grab) - natural
        }
        offset = o
        guard armed else { return }
        let p = CGPoint(x: p.x + windowMinX(bar) - homeMinX, y: p.y)
        // (No correction here any more: the bar does not move during a drag, and the first box DOES slide when the strip
        // next to the notch is right-aligned and a slot opens, so "undoing" its shift made the target flip back and forth.)
        var t: SpaceDrop?
        // Every display's box is a target on any bar. The number is the "display" spot; the rest of the box,
        // and a little room past its right edge (a display with no full-screen apps has almost no box
        // beyond its number), is the "space" spot. The closest box wins where they overlap.
        var best: (g: DisplayGroup, d: CGFloat)?
        for g in m.displays {
            guard let box = h("box-\(g.id)"), p.y >= box.minY - 40, p.y <= box.maxY + 40 else { continue }
            // A display with no full-screen apps has only its number: give it a wide spot beside the number to drop into.
            let right = box.maxX + (Layout.fullscreens(g).filter { $0.id != dragging }.isEmpty ? 70 : 12)
            guard p.x >= box.minX - 6, p.x <= right else { continue }
            let d = abs(p.x - box.midX)
            if best == nil || d < best!.d { best = (g, d) }
        }
        if let g = best?.g, let box = h("box-\(g.id)") {
            // Only the number itself (not the box around it) means "leave full screen onto this desktop".
            // Sticky edges (hysteresis): the pointer has to cross a boundary by a few points before the spot changes,
            // so hovering right on a line never makes the highlight and the dragged icon blink between two spots.
            let sticky: CGFloat = 6
            var desktopEdge: CGFloat = .infinity
            if let n = h("num-\(g.id)") { desktopEdge = n.maxX + 1 }
            var edge = desktopEdge
            if target == .desktop(g.id) { edge += sticky }
            else if let n = h("num-\(g.id)"), n.minX <= box.minX + 40 { edge += 14 }   // the first (Desktop 1) number is easier to reach: it gets a wider hit zone
            else if let cur = target, Self.display(of: cur) == g.id { edge -= sticky }
            if desktopEdge.isFinite, p.x >= box.minX - 6, p.x <= edge { t = .desktop(g.id) }
            else {
                let others = Layout.fullscreens(g).filter { $0.id != dragging }
                let mids = others.map { h("app-\($0.id)")?.midX ?? .infinity }
                var k = mids.filter { $0 < p.x }.count
                if case .slot(let d, let cur)? = target, d == g.id {
                    // Keep the current slot while the pointer is within a few points of a neighbour's centre.
                    let lo = mids.filter { $0 < p.x - sticky }.count, hi = mids.filter { $0 < p.x + sticky }.count
                    if cur >= lo, cur <= hi { k = cur }
                }
                t = .slot(g.id, k)
            }
        }
        // Crossing the small gap between two boxes keeps the last spot instead of closing the slot and reopening it.
        let boxes = m.displays.compactMap { h("box-\($0.id)") }
        if t == nil, target != nil,
           let lo = boxes.map(\.minX).min(), let hi = boxes.map(\.maxX).max(), let b = boxes.first,
           p.x >= lo - slotW, p.x <= hi + slotW,
           p.y >= b.minY - 40, p.y <= b.maxY + 40 { t = target }
        if t != target { withAnimation(SpaceDragModel.live) { target = t }; hint(t, m) }   // the drop spot is picked at once; the bar then flows into place
    }

    /// One spring for the whole drop: the bar takes its new order and the dragged app glides
    /// from the pointer into its place in the same motion.
    static let drop = Animation.spring(response: 0.26, dampingFraction: 0.88)
    /// While dragging: neighbours slide apart and close up like the Dock, quick enough to feel attached to the pointer.
    static let live = Animation.interactiveSpring(response: 0.14, dampingFraction: 0.86, blendDuration: 0.06)   // settles without wobble

    func end(model m: SpacesModel) {
        NSCursor.pop()
        reserve = false; armed = true
        lastHintDragging = nil
        onHint(bar, nil)
        droppedAt = Date()
        var move: (Int, SpaceDrop)?
        if let id = dragging, let t = target,
           let from = m.displays.first(where: { g in g.spaces.contains { $0.id == id } }),
           let i = Layout.fullscreens(from).firstIndex(where: { $0.id == id }) {
            if case .slot(let d, let k) = t, d == from.id, k == i {} else { move = (id, t) }   // dropped where it was: nothing to do
        }
        withAnimation(Self.drop) {
            if let (id, t) = move { SpaceMover.start(space: id, to: t, model: m) }
            dragging = nil; offset = .zero; target = nil; source = nil
        }
    }
}

/// Moves full-screen windows between Spaces with Accessibility: leave full screen, move the
/// window to the right display, go full screen again, then fix the order. macOS has no call to
/// place a Space directly, so the order is fixed by re-entering full screen on the neighbours
/// (a new full-screen Space always lands next to its desktop).
enum SpaceMover {
    private static let q = DispatchQueue(label: "melcolm.spacemove")
    private(set) static var busy = false

    static func start(space id: Int, to t: SpaceDrop, model m: SpacesModel) {
        guard !busy, SpacesModel.ensureAccessibility(), let info = fullInfo(space: id) else { NSSound.beep(); return }
        busy = true
        m.preview(moving: id, to: t)
        q.async {
            switch t {
            case .desktop(let d): toDesktop(pid: info.pid, wid: info.wid, display: d)
            case .slot(let d, let k):
                move(pid: info.pid, wid: info.wid, display: d, index: k)
            }
            DispatchQueue.main.async { busy = false; m.endPreview() }
        }
    }

    // MARK: reading Spaces

    static func raw() -> [NSDictionary] { (moveDisplaySpaces(moveConn())?.takeRetainedValue() as? [NSDictionary]) ?? [] }

    /// Two apps side by side (Split View) share one Space. Those are never moved or re-entered.
    static func isSplit(_ s: NSDictionary) -> Bool {
        (((s["TileLayoutManager"] as? NSDictionary)?["TileSpaces"] as? [Any])?.count ?? 1) > 1
    }

    /// The Split View Spaces right now (the bar won't let these be dragged).
    static func splitIDs() -> Set<Int> {
        Set(raw().flatMap { ($0["Spaces"] as? [NSDictionary]) ?? [] }.filter(isSplit).compactMap { ($0["ManagedSpaceID"] as? Int) ?? ($0["id64"] as? Int) })
    }

    /// The window filling a full-screen Space (older Spaces only list it under their tile).
    static func wid(_ s: NSDictionary) -> Int {
        (s["fs_wid"] as? Int)
            ?? (((s["TileLayoutManager"] as? NSDictionary)?["TileSpaces"] as? [NSDictionary])?.first?["TileWindowID"] as? Int) ?? 0
    }
    static func pid(_ s: NSDictionary) -> Int? {
        (s["pid"] as? Int) ?? (((s["TileLayoutManager"] as? NSDictionary)?["TileSpaces"] as? [NSDictionary])?.first?["pid"] as? Int)
    }

    /// The app and window that own a full-screen Space (nil for Split View).
    static func fullInfo(space id: Int) -> (pid: pid_t, wid: CGWindowID)? {
        for d in raw() {
            for s in (d["Spaces"] as? [NSDictionary]) ?? [] where ((s["ManagedSpaceID"] as? Int) ?? (s["id64"] as? Int)) == id {
                let w = wid(s)
                guard !isSplit(s), let pid = pid(s), w != 0 else { return nil }
                let wid = w
                return (pid_t(pid), CGWindowID(wid))
            }
        }
        return nil
    }

    /// The full-screen Spaces of a display, left to right: their window, and whether it's a Split View pair.
    static func order(_ display: String) -> [(wid: CGWindowID, split: Bool)] {
        guard let d = raw().first(where: { ($0["Display Identifier"] as? String) == display }) else { return [] }
        return ((d["Spaces"] as? [NSDictionary]) ?? []).compactMap { s in
            (s["type"] as? Int) == 4 ? (CGWindowID(wid(s)), isSplit(s)) : nil
        }
    }

    static func screen(_ display: String) -> NSScreen? {
        NSScreen.screens.first { SpacesModel.uuid(of: $0) == display }
            ?? (display == "Main" ? NSScreen.screens.first : nil)
    }

    // MARK: Accessibility

    static func window(pid: pid_t, wid: CGWindowID) -> AXUIElement? {
        func id(_ w: AXUIElement) -> CGWindowID { var n: CGWindowID = 0; _ = axWindowID(w, &n); return n }
        let app = AXUIElementCreateApplication(pid)
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v)
        if let w = (v as? [AXUIElement])?.first(where: { id($0) == wid }) { return w }
        if let w = WebAX.windowsEverywhere(pid).first(where: { id($0) == wid }) { return w }
        // Not reachable from here: bring the app forward (macOS goes to its Space), then ask again.
        DispatchQueue.main.sync { NSRunningApplication(processIdentifier: pid)?.activate() }
        for _ in 0 ..< 12 {
            Thread.sleep(forTimeInterval: 0.15)
            var list: CFTypeRef?
            AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list)
            if let w = (list as? [AXUIElement])?.first(where: { id($0) == wid }) { return w }
        }
        var main: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &main)
        if let m = main, CFGetTypeID(m) == AXUIElementGetTypeID(), isFull(m as! AXUIElement) { return (m as! AXUIElement) }
        return nil
    }

    static func isFull(_ w: AXUIElement) -> Bool {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(w, "AXFullScreen" as CFString, &v)
        return (v as? Bool) ?? false
    }

    @discardableResult
    static func setFull(_ w: AXUIElement, _ on: Bool, pid: pid_t) -> Bool {
        if isFull(w) == on { return true }
        var err = AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, on as CFBoolean)
        if err != .success {
            // Some apps only take it while they're in front.
            DispatchQueue.main.sync { NSRunningApplication(processIdentifier: pid)?.activate() }
            Thread.sleep(forTimeInterval: 0.5)
            err = AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, on as CFBoolean)
        }
        // Go on the moment macOS has made (or removed) the Space, plus a short beat for its animation.
        var wid: CGWindowID = 0; _ = axWindowID(w, &wid)
        func hasSpace() -> Bool { raw().contains { (($0["Spaces"] as? [NSDictionary]) ?? []).contains { ($0["type"] as? Int) == 4 && CGWindowID(Self.wid($0)) == wid } } }
        let until = Date().addingTimeInterval(5)
        var asked = Date()
        while Date() < until, isFull(w) != on || hasSpace() != on {
            Thread.sleep(forTimeInterval: 0.04)
            // macOS ignores the request while it's still animating the last one: ask again.
            if UserDefaults.standard.bool(forKey: "debugLog") { BrowserMedia.log("spacemove t full=\(isFull(w)) space=\(hasSpace())") }
            if Date().timeIntervalSince(asked) > 0.7, isFull(w) != on {
                err = AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, on as CFBoolean); asked = Date()
            }
        }
        Thread.sleep(forTimeInterval: on ? 0.45 : 0.55)
        BrowserMedia.log("spacemove full=\(on) err=\(err.rawValue) now=\(isFull(w))")
        return isFull(w) == on
    }

    private static func point(_ w: AXUIElement, _ k: String) -> CGPoint? {
        var v: CFTypeRef?; var p = CGPoint.zero
        guard AXUIElementCopyAttributeValue(w, k as CFString, &v) == .success, let v else { return nil }
        AXValueGetValue(v as! AXValue, .cgPoint, &p); return p
    }
    private static func size(_ w: AXUIElement) -> CGSize? {
        var v: CFTypeRef?; var s = CGSize.zero
        guard AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &v) == .success, let v else { return nil }
        AXValueGetValue(v as! AXValue, .cgSize, &s); return s
    }

    /// Screen frames in Accessibility's top-left coordinates.
    private static func axRect(_ r: CGRect) -> CGRect {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    /// Puts the window in the middle of a display, shrunk to fit if needed.
    static func place(_ w: AXUIElement, on screen: NSScreen, onlyIfElsewhere: Bool) {
        let vis = axRect(screen.visibleFrame)
        if onlyIfElsewhere, let p = point(w, kAXPositionAttribute), axRect(screen.frame).contains(CGPoint(x: p.x + 40, y: p.y + 10)) { return }
        var s = size(w) ?? CGSize(width: vis.width * 0.7, height: vis.height * 0.7)
        s.width = min(s.width, vis.width); s.height = min(s.height, vis.height)
        var o = CGPoint(x: vis.midX - s.width / 2, y: vis.midY - s.height / 2)
        if let sv = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv) }
        if let pv = AXValueCreate(.cgPoint, &o) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, pv) }
        Thread.sleep(forTimeInterval: 0.3)
    }

    // MARK: the moves

    static func toDesktop(pid: pid_t, wid: CGWindowID, display: String) {
        guard let w = window(pid: pid, wid: wid) else { BrowserMedia.log("spacemove no window \(wid)"); return }
        guard setFull(w, false, pid: pid) else { return }
        if let s = screen(display) { place(w, on: s, onlyIfElsewhere: true) }
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        DispatchQueue.main.async { NSRunningApplication(processIdentifier: pid)?.activate() }
    }

    /// macOS always puts a newly full-screened app last on its display. So to get the wanted order,
    /// keep the longest run at the front that's already in order, and send only the rest to the back
    /// (leave + re-enter full screen) one by one. A swap of two apps re-enters just one of them.
    static func move(pid: pid_t, wid: CGWindowID, display: String, index k: Int) {
        let now = order(display)
        let cross = !now.contains { $0.wid == wid }
        var want = now.filter { $0.wid != wid }
        want.insert((wid, false), at: min(k, want.count))
        // Already-in-order front run (the moved app can't stay put if it's coming from another display).
        var keep = 0, j = 0
        while keep < want.count {
            let x = want[keep].wid
            if cross && x == wid { break }
            guard let at = now[j...].firstIndex(where: { $0.wid == x }) else { break }
            j = at + 1; keep += 1
        }
        let cycle = Array(want.dropFirst(keep))
        BrowserMedia.log("spacemove now \(now.map(\.wid)) want \(want.map(\.wid)) re-enter \(cycle.map(\.wid))")
        // Re-entering a Split View pair would pull it apart, so then only the dragged app moves.
        let blocked = cycle.contains { $0.wid != wid && ($0.split || $0.wid == 0) }
        for o in (blocked ? [(wid, false)] : cycle).map(\.0) {
            let op = o == wid ? pid : (owner(o) ?? 0)
            guard let ow = window(pid: op, wid: o) else { continue }
            guard setFull(ow, false, pid: op) else { continue }
            if o == wid, let s = screen(display) { place(ow, on: s, onlyIfElsewhere: true) }
            setFull(ow, true, pid: op)
        }
        BrowserMedia.log("spacemove done \(order(display).map(\.wid))")
        // Finish on the app that was moved.
        DispatchQueue.main.async { NSRunningApplication(processIdentifier: pid)?.activate() }
    }

    private static func owner(_ wid: CGWindowID) -> pid_t? {
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], wid) as? [[String: Any]] else { return nil }
        return info.first?[kCGWindowOwnerPID as String] as? pid_t
    }
}

// MARK: - Settings: the Dragging box on Spaces

struct DragSpacesCard: View {
    /// Dragging apps on the bar is always on (a permanent feature), so there is nothing to switch.
    let on = true

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hand.draw.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(accent)
                        .frame(width: 30, height: 30).background(NeonBox(color: accent, radius: 8, strength: 0.5))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Drag apps between Spaces").font(.system(size: 13, weight: .heavy))
                        Text("Grab a full-screen app on the bar and drop it where you want it.")
                            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 11, weight: .bold))
                            Text("Always on").font(.system(size: 11, weight: .heavy))
                        }
                        .foregroundStyle(.white).padding(.horizontal, 9).frame(height: 24)
                        .background(Capsule().fill(Color(red: 0.2, green: 0.78, blue: 0.35)))
                        Text("Can't be turned off").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .help("Dragging apps between Spaces is a permanent feature. It stays on.")
                }
                VStack(spacing: 8) {
                    rule(true, "Drop it between two apps", "The others slide aside to make room, and it moves there, on this display or another one.") { betweenPicture }
                    rule(true, "Drop it on a display number", "It leaves full screen and goes onto that desktop.") { numberPicture }
                    rule(false, "Desktops and Split View pairs", "The numbers themselves, and two apps sharing a box, can't be dragged.") { cantPicture }
                }
                .opacity(on ? 1 : 0.45)
            }
        }
    }

    func rule<P: View>(_ ok: Bool, _ title: String, _ text: String, @ViewBuilder _ pic: () -> P) -> some View {
        HStack(spacing: 10) {
            ZStack { pic() }
                .frame(width: 118, height: 42)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.09)], startPoint: .top, endPoint: .bottom)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : .red)
                        .font(.system(size: 11, weight: .bold))
                    Text(title).font(.system(size: 11.5, weight: .bold))
                }
                Text(text).font(.system(size: 10.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // Small drawings of the bar
    func app(_ c: Color, _ t: String = "", lifted: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(c).frame(width: 13, height: 13)
            .overlay(Text(t).font(.system(size: 7.5, weight: .heavy)).foregroundStyle(.white))
            .shadow(color: lifted ? BarColor.space.color.opacity(0.9) : .clear, radius: 4)
    }
    func num(_ n: String, glow: Bool = false) -> some View {
        Text(n).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(glow ? .white : accent)
            .frame(width: 13, height: 15)
            .background(RoundedRectangle(cornerRadius: 3.5).fill(glow ? BarColor.space.color.opacity(0.35) : .clear)
                .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(glow ? BarColor.space.color : .clear, lineWidth: 1)))
    }
    func strip<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 3) { c() }.padding(.horizontal, 5).frame(height: 19)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.45), lineWidth: 0.8))
    }
    var insertBar: some View { Capsule().fill(BarColor.space.color).frame(width: 2.5, height: 14).shadow(color: BarColor.space.color, radius: 3) }

    var betweenPicture: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) { Spacer().frame(width: 44); app(.orange, lifted: true) ; Image(systemName: "arrow.down.right").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.8)) }
            strip { num("2"); app(.purple, "M"); insertBar; app(.blue) }
        }
    }
    var numberPicture: some View {
        HStack(spacing: 6) {
            strip { num("1", glow: true); app(.blue) }
            Image(systemName: "arrow.left").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.8))
            app(.orange, lifted: true)
        }
    }
    var cantPicture: some View {
        HStack(spacing: 8) {
            strip { num("1") }.overlay(alignment: .topTrailing) { cross }
            strip { app(.purple, "M"); app(.blue) }.overlay(alignment: .topTrailing) { cross }
        }
    }
    var cross: some View {
        Image(systemName: "xmark").font(.system(size: 6.5, weight: .black)).foregroundStyle(.white)
            .frame(width: 11, height: 11).background(Circle().fill(.red)).offset(x: 5, y: -5)
    }
}
