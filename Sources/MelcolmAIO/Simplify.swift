import AppKit
import CoreLocation
import SwiftUI

// MARK: - Search lands on the switch

/// Settings search: picking a result opens its tab, scrolls to that exact setting and makes it glow for a moment.
final class SettingsJump: ObservableObject {
    static let shared = SettingsJump()
    @Published var target: String?
    func go(_ id: String) {
        target = nil
        DispatchQueue.main.async { self.target = id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.target == id { withAnimation(.easeOut(duration: 0.4)) { self?.target = nil } }
        }
    }
}

/// Marks a setting as a place search can jump to (its id is its title), and draws the glow when it is the one.
struct JumpAnchor: ViewModifier {
    let id: String
    @ObservedObject var jump = SettingsJump.shared
    func body(content: Content) -> some View {
        content.id(id)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accent, lineWidth: 2).padding(-4)
                .shadow(color: accent.opacity(0.8), radius: 6)
                .opacity(jump.target == id ? 1 : 0)
                .animation(.easeOut(duration: 0.25), value: jump.target)
                .allowsHitTesting(false))
    }
}
extension View { func jumpAnchor(_ id: String) -> some View { modifier(JumpAnchor(id: id)) } }

/// Wraps a page's scroll view so a search jump scrolls the setting into the middle.
struct JumpScroll<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) { content }
                .onReceive(SettingsJump.shared.$target) { t in
                    guard let t else { return }
                    // Give a newly opened tab a moment to lay out before scrolling.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(t, anchor: .center) } }
                }
        }
    }
}

// MARK: - Hints and small print

/// The small hint lines around the app. Each can be ticked off in Settings ▸ Display & Colors, and each
/// goes away by itself after you've seen it a few times (unless you turn that off).
enum Hint: String, CaseIterable, Identifiable {
    case space, artwork, links, pictures
    var id: String { rawValue }
    var key: String { self == .space ? "showSpaceHint" : "hint.\(rawValue)" }
    var seenKey: String { "hintSeen.\(rawValue)" }
    var title: String {
        switch self {
        case .space: "Space reminder under the bar"
        case .artwork: "\u{201C}Click the artwork\u{201D} under the player"
        case .links: "Settings links at the bottom of pages"
        case .pictures: "Picture and caption at the top of each Settings tab"
        }
    }
    var sample: String {
        switch self {
        case .space: "← → switch Space · wraps · only while the bar is open"
        case .artwork: "Click the artwork to open it where it's playing"
        case .links: "⚙ Sound Settings ↗"
        case .pictures: "A small drawing and a line about what the tab changes"
        }
    }
    static let limit = 5
    static var autoHide: Bool { (Prefs.d.object(forKey: "hintsAutoHide") as? Bool) ?? true }
    var on: Bool { (Prefs.d.object(forKey: key) as? Bool) ?? true }
    var seen: Int { Prefs.d.integer(forKey: seenKey) }
    var visible: Bool { on && (!Hint.autoHide || seen < Hint.limit) }
    /// Counts one more look, at most once a minute (a page redrawing doesn't count).
    func markSeen() {
        let k = "hintSeenAt.\(rawValue)", now = Date().timeIntervalSinceReferenceDate
        guard now - Prefs.d.double(forKey: k) > 60, seen < Hint.limit else { return }
        Prefs.d.set(now, forKey: k); Prefs.d.set(seen + 1, forKey: seenKey)
    }
    func showAgain() { Prefs.d.set(true, forKey: key); Prefs.d.removeObject(forKey: seenKey); Prefs.d.removeObject(forKey: "hintSeenAt.\(rawValue)") }
}

/// Shows its content only while that hint is on (and not yet seen too often). Counts a look when it goes away.
struct HintGate<C: View>: View {
    let hint: Hint
    @ViewBuilder var content: C
    @AppStorage var on: Bool
    @AppStorage var seen: Int
    @AppStorage("hintsAutoHide") var auto = true
    init(_ hint: Hint, @ViewBuilder content: () -> C) {
        self.hint = hint; self.content = content()
        _on = AppStorage(wrappedValue: true, hint.key)
        _seen = AppStorage(wrappedValue: 0, hint.seenKey)
    }
    var body: some View {
        if on && (!auto || seen < Hint.limit) { content.onDisappear { hint.markSeen() } }
    }
}

/// Settings ▸ Display & Colors ▸ Hints and small print: one tick per hint line.
struct HintSettings: View {
    @AppStorage("hintsAutoHide") var auto = true
    @StateObject private var tick = Tick()
    final class Tick: ObservableObject {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hide each hint after \(Hint.limit) looks").font(.system(size: 12.5, weight: .medium))
                    Text("You learn it, then it gets out of the way.").font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $auto).labelsHidden()
            }
            Hairline().padding(.vertical, 2)
            ForEach(Hint.allCases.filter { $0 != .space }) { h in row(h) }   // the Space reminder lives in Look ▸ Space reminder
            Button { Hint.allCases.forEach { $0.showAgain() }; tick.objectWillChange.send() } label: {
                Label("Show every hint again", systemImage: "arrow.counterclockwise").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
            }.buttonStyle(.plain).padding(.top, 2)
        }
    }

    func row(_ h: Hint) -> some View {
        let shown = h.visible
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(h.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if h.on && auto {
                    Text(shown ? "\(Hint.limit - h.seen) looks left" : "Seen, hidden").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Toggle("", isOn: Binding(get: { h.on }, set: { v in if v { h.showAgain() } else { Prefs.d.set(false, forKey: h.key) }; tick.objectWillChange.send() }))
                    .labelsHidden()
            }
            // What it looks like, dimmed when it won't show.
            Text(h.sample).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, 8).frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .opacity(shown ? 1 : 0.35)
            Hairline().padding(.top, 4)
        }
    }
}

// MARK: - Permissions in one checklist

/// Settings ▸ General ▸ Start up and permissions: every permission the app uses, a tick when it's allowed
/// and a Fix button when it isn't.
struct PermissionsList: View {
    struct Perm: Identifiable { let id: String; let icon: String; let name: String; let why: String; let pane: String; let ok: Bool? }

    static func all() -> [Perm] {
        let notif = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist"
        var l: [Perm] = [
            Perm(id: "ax", icon: "hand.raised.fill", name: "Accessibility", why: "Switch Spaces, drag windows, keys", pane: "Privacy_Accessibility", ok: AXIsProcessTrusted()),
            Perm(id: "fda", icon: "externaldrive.fill", name: "Full Disk Access", why: "The Notifications page", pane: "Privacy_AllFiles", ok: FileManager.default.isReadableFile(atPath: notif)),
            Perm(id: "screen", icon: "rectangle.dashed.badge.record", name: "Screen Recording", why: "A picture of the window while you drag it", pane: "Privacy_ScreenCapture", ok: CGPreflightScreenCaptureAccess()),
        ]
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil {
            l.append(Perm(id: "chrome", icon: "play.rectangle.fill", name: "Control Google Chrome", why: "Music and videos playing in Chrome tabs", pane: "Privacy_Automation", ok: automation("com.google.Chrome")))
        }
        let loc = CLLocationManager().authorizationStatus
        l.append(Perm(id: "loc", icon: "location.fill", name: "Location", why: "Wi-Fi network names (macOS asks for it)", pane: "Privacy_LocationServices",
                      ok: loc == .notDetermined ? nil : (loc == .authorizedAlways || loc == .authorized)))
        return l
    }

    /// Whether macOS lets this app send Apple Events to that app. nil = not asked yet (or the app isn't running).
    static func automation(_ bundle: String) -> Bool? {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first != nil else { return nil }
        var target = AEAddressDesc()
        let id = Array(bundle.utf8)
        guard AECreateDesc(typeApplicationBundleID, id, id.count, &target) == noErr else { return nil }
        defer { AEDisposeDesc(&target) }
        let s = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false)
        if s == noErr { return true }
        if s == OSStatus(errAEEventNotPermitted) { return false }
        return nil
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 3)) { _ in
            let list = Self.all()
            let good = list.filter { $0.ok == true }.count
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: good == list.count ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(good == list.count ? Color.green : Color.orange)
                    Text(good == list.count ? "Everything is allowed" : "\(good) of \(list.count) allowed")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                }.padding(.bottom, 6)
                ForEach(list) { p in
                    VStack(spacing: 0) {
                        HStack(spacing: 9) {
                            Image(systemName: p.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(p.ok == true ? Color.green.opacity(0.35) : Color.white.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).font(.system(size: 12.5, weight: .medium))
                                Text(p.why).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if p.ok == true {
                                Label("Allowed", systemImage: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.green)
                            } else {
                                Button { SystemModel.open("com.apple.preference.security?\(p.pane)") } label: {
                                    Text(p.ok == nil ? "Not asked yet" : "Fix").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 10).frame(height: 22).background(Capsule().fill(p.ok == nil ? Color.white.opacity(0.14) : accent))
                                }.buttonStyle(PressStyle()).help("Open System Settings ▸ Privacy & Security")
                            }
                        }.frame(minHeight: 36)
                        Hairline()
                    }.jumpAnchor("perm.\(p.id)")
                }
                Text("After a new build macOS can forget Accessibility: if it says Fix while it looks on, switch it off and on.")
                    .font(.system(size: 10.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
        }
    }
}

// MARK: - The one smart spot beside the arrow

/// The time, for the bar when no timer or music is on. Redraws once a minute.
struct BarClock: View {
    var body: some View {
        TimelineView(.everyMinute) { ctx in
            Text(ctx.date, format: .dateTime.hour().minute())
                .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(BarColor.status.color).lineLimit(1)
        }
    }
}
