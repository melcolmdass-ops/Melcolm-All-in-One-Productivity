import AppKit
import SwiftUI
import ApplicationServices

/// Window views: drop a window on a Split, Triple or Quad spot and it is arranged with your most
/// recent other windows on that display, straight away (no pop-up). Fewer windows open than the view
/// holds? Only the ones there are get placed.
enum WindowView: String, CaseIterable, Identifiable {
    case split, triple, quad
    var id: String { rawValue }
    var title: String { self == .split ? "Split view" : self == .triple ? "Triple view" : "Quad view" }
    var icon: String { self == .split ? "rectangle.split.2x1" : self == .triple ? "rectangle.split.3x1" : "rectangle.split.2x2" }
    var count: Int { self == .split ? 2 : self == .triple ? 3 : 4 }
    var blurb: String {
        switch self {
        case .split: "The window you drop takes the left, your most recent other window the right."
        case .triple: "Three side by side: the one you drop, then your two most recent."
        case .quad: "Four in a grid: the one you drop top left, then your three most recent."
        }
    }

    /// The gap between windows (and around them) when "Keep gaps" is on.
    static let gap: CGFloat = 10

    /// Columns and rows of the view's grid.
    var grid: (cols: Int, rows: Int) { self == .split ? (2, 1) : self == .triple ? (3, 1) : (2, 2) }

    /// The spots, in reading order, inside `r` (top-left coords). Every spot is the same size, with one
    /// gap between windows and around the edge.
    func slots(in r: CGRect, gap g: CGFloat) -> [CGRect] {
        let (c, n) = grid
        let w = (r.width - CGFloat(c + 1) * g) / CGFloat(c), h = (r.height - CGFloat(n + 1) * g) / CGFloat(n)
        return (0..<n).flatMap { row in (0..<c).map { col in
            CGRect(x: (r.minX + g + CGFloat(col) * (w + g)).rounded(), y: (r.minY + g + CGFloat(row) * (h + g)).rounded(),
                   width: w.rounded(.down), height: h.rounded(.down))
        } }
    }

    /// The spots for exactly `count` windows: a Quad view with 3 windows still uses 3 equal columns, etc.
    static func fitted(count n: Int, in r: CGRect, gap g: CGFloat, base: WindowView) -> [CGRect] {
        switch n {
        case 1: return [CGRect(x: r.minX + g, y: r.minY + g, width: r.width - 2 * g, height: r.height - 2 * g).integral]
        case 2: return WindowView.split.slots(in: r, gap: g)
        case 3: return WindowView.triple.slots(in: r, gap: g)
        default: return base.slots(in: r, gap: g)
        }
    }

    struct Win { let pid: pid_t; let wid: CGWindowID; var thumb: CGRect? = nil }

    /// Stage Manager on? (Then the other apps sit as small thumbnails at the screen's edge.)
    static var stageManager: Bool {
        (CFPreferencesCopyAppValue("GloballyEnabled" as CFString, "com.apple.WindowManager" as CFString) as? Bool) ?? false
    }

    /// Other windows on this display, most recently used first: the ones on screen (front to back),
    /// then, with Stage Manager on, the thumbnails in its strip at the edge (top one first).
    static func recent(excluding wid: CGWindowID, on display: CGRect) -> [Win] {
        let me = ProcessInfo.processInfo.processIdentifier
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        let stage = stageManager
        var out: [Win] = [], strip: [Win] = []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let p = w[kCGWindowOwnerPID as String] as? pid_t, p != me,
                  let n = w[kCGWindowNumber as String] as? CGWindowID, n != wid,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  (w[kCGWindowAlpha as String] as? CGFloat ?? 1) > 0.1,
                  let app = NSRunningApplication(processIdentifier: p), app.activationPolicy == .regular else { continue }
            // Testing only: `-debugArrangeOnly "TextEdit,Calculator"` limits which apps can be picked.
            if let only = UserDefaults.standard.string(forKey: "debugArrangeOnly"),
               !only.split(separator: ",").contains(where: { $0 == app.localizedName ?? "" }) { continue }
            let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            guard display.contains(CGPoint(x: r.midX, y: r.midY)) else { continue }
            if r.width > 200, r.height > 150 { out.append(Win(pid: p, wid: n)); continue }
            // A Stage Manager thumbnail: small, standing at the left or right edge of the screen.
            let atEdge = r.minX - display.minX < 160 || display.maxX - r.maxX < 160
            if stage, atEdge, r.width >= 30, r.height >= 30, r.width < 260, r.height < 300,
               !strip.contains(where: { $0.pid == p }) {   // one per app group: a click brings the whole group
                strip.append(Win(pid: p, wid: n, thumb: r))
            }
        }
        strip.sort { ($0.thumb?.minY ?? 0) < ($1.thumb?.minY ?? 0) }
        return out + strip.filter { s in !out.contains { $0.pid == s.pid && $0.wid == s.wid } }
    }

    /// Where a window is right now (top-left coords), or nil if macOS no longer lists it.
    static func bounds(_ wid: CGWindowID) -> CGRect? {
        guard let d = (CGWindowListCopyWindowInfo([.optionIncludingWindow], wid) as? [[String: Any]])?.first,
              let b = d[kCGWindowBounds as String] as? [String: CGFloat] else { return nil }
        return CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
    }

    /// Posts a pointer event (our own: the drag tap lets it through).
    private static func mouse(_ t: CGEventType, _ p: CGPoint, shift: Bool = false) {
        OptionDrag.passThroughUntil = Date().addingTimeInterval(1)
        // A private source: the Control key you are still holding must not leak into these clicks (it would make them right-clicks).
        let e = CGEvent(mouseEventSource: CGEventSource(stateID: .privateState), mouseType: t, mouseCursorPosition: p, mouseButton: .left)
        e?.flags = shift ? .maskShift : []
        e?.post(tap: .cghidEventTap)
    }

    /// Stage Manager: brings a window that's sitting in the strip onto the stage you're on. The strip hides when a
    /// window covers the screen's edge, so the pointer rests on the edge first to slide it back in, then
    /// shift-clicks the window's thumbnail (Stage Manager's own "add to this stage").
    static func addToStage(_ wid: CGWindowID, display: CGRect) {
        guard var t = bounds(wid), t.width < 260 else { return }      // already full size: it's on the stage
        let left = t.midX < display.midX
        if t.minX < display.minX + 2 || t.maxX > display.maxX - 2 {
            let edge = CGPoint(x: left ? display.minX + 1 : display.maxX - 2, y: min(max(t.midY, display.minY + 60), display.maxY - 60))
            for dx in [0.0, 1.0, 0.0] { mouse(.mouseMoved, CGPoint(x: edge.x + (left ? dx : -dx), y: edge.y)); Thread.sleep(forTimeInterval: 0.08) }
            // Wait only until the strip has slid in (it used to be a fixed 0.6 s).
            let until = Date().addingTimeInterval(0.6)
            while Date() < until, let n = bounds(wid), n.minX < display.minX + 2 || n.maxX > display.maxX - 2 { Thread.sleep(forTimeInterval: 0.04) }
            Thread.sleep(forTimeInterval: 0.05)
            guard let n = bounds(wid) else { return }
            t = n
            guard t.minX >= display.minX, t.maxX <= display.maxX else { return }
        }
        let at = CGPoint(x: t.midX, y: t.midY)
        mouse(.mouseMoved, at); Thread.sleep(forTimeInterval: 0.05)
        mouse(.leftMouseDown, at, shift: true); Thread.sleep(forTimeInterval: 0.05)
        mouse(.leftMouseUp, at, shift: true)
        waitOut(wid, max: 0.45)
    }

    /// Waits until a strip thumbnail has grown back into a full window (or `max` seconds pass).
    static func waitOut(_ wid: CGWindowID, max: Double) {
        let until = Date().addingTimeInterval(max)
        while Date() < until { if let b = bounds(wid), b.width >= 260 { Thread.sleep(forTimeInterval: 0.06); return }; Thread.sleep(forTimeInterval: 0.03) }
    }

    /// Arranges the dropped window plus the most recent others into this view. `visible` is the
    /// display's usable area and `display` the whole display, both in top-left screen coords.
    func arrange(pid: pid_t, wid: CGWindowID, visible: CGRect, display: CGRect, keepInPlace: Bool = false) {
        let gap: CGFloat = Prefs.bool("viewGaps") ? Self.gap : 0
        DispatchQueue.global(qos: .userInitiated).async {
            let stage = Self.stageManager
            // Let Stage Manager finish settling after the drop (it may have just sent the last app to its strip).
            if stage { Thread.sleep(forTimeInterval: keepInPlace ? 0.08 : 0.3) }
            let others = Self.recent(excluding: wid, on: display).filter { w in
                // Never pull a full-screen window out of its Space.
                guard let ax = SpaceMover.window(pid: w.pid, wid: w.wid) else { return false }
                return !SpaceMover.isFull(ax)
            }
            let wins = [Win(pid: pid, wid: wid)] + others.prefix(count - 1)
            // Exactly the view you chose: Triple always makes three spots, even with fewer windows open.
            let spots = self.slots(in: visible, gap: gap)
            BrowserMedia.log("views \(self.rawValue) stage=\(stage) wins=\(wins.map { "\($0.wid)\($0.thumb != nil ? "T" : "")" })")
            // Stage Manager first: bring the other windows onto this stage BEFORE anything moves (the dropped window is
            // already the front app, so nothing gets sent back to the strip). Then every window goes to its spot once.
            if stage {
                let back = CGEvent(source: nil)?.location ?? .zero
                for w in wins.dropFirst() { Self.addToStage(w.wid, display: display) }
                CGWarpMouseCursorPosition(back)
            }
            // Windows already on the desktop stay where they are: each takes the spot nearest to it, and the window you
            // dropped (then the ones from the strip) takes the spots that are left, leftmost first.
            var order = [Win?](repeating: nil, count: spots.count)
            if keepInPlace {
                for w in wins.dropFirst() where w.thumb == nil {
                    guard let b = Self.bounds(w.wid) else { continue }
                    let free = spots.indices.filter { order[$0] == nil }
                    if let i = free.min(by: { hypot(spots[$0].midX - b.midX, spots[$0].midY - b.midY) < hypot(spots[$1].midX - b.midX, spots[$1].midY - b.midY) }) { order[i] = w }
                }
            }
            var rest = wins.filter { w in !order.contains { $0?.wid == w.wid } }
            for i in order.indices where order[i] == nil && !rest.isEmpty { order[i] = rest.removeFirst() }
            let placed: [(Win, CGRect)] = zip(order, spots).compactMap { o, r in o.map { ($0, r) } }
            // One movement each, back to front so the dropped window ends up on top.
            for (w, r) in placed.filter({ $0.0.wid != wid }) + placed.filter({ $0.0.wid == wid }) {
                guard let ax = SpaceMover.window(pid: w.pid, wid: w.wid) else { continue }
                OptionDrag.setFrame(ax, app: AXUIElementCreateApplication(w.pid), to: r, within: visible)
            }
            DispatchQueue.main.sync {
                if let ax = SpaceMover.window(pid: pid, wid: wid) { AXUIElementPerformAction(ax, kAXRaiseAction as CFString) }
                // With Stage Manager the dropped app is already in front; activating it again would send the rest to the strip.
                if !stage { NSRunningApplication(processIdentifier: pid)?.activate() }
            }
            BrowserMedia.log("views placed \(wins.map { "\($0.wid)=\(Self.bounds($0.wid).map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height))" } ?? "-")" })")
        }
    }
}
