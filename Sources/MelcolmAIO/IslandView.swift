import CoreAudio
import SwiftUI

let accent = Color(red: 0.40, green: 0.62, blue: 1.0)
let accent2 = Color(red: 0.62, green: 0.45, blue: 1.0)
let accentGradient = LinearGradient(colors: [Color(red: 0.36, green: 0.66, blue: 1.0), Color(red: 0.58, green: 0.42, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing)

struct IslandView: View {
    @EnvironmentObject var state: IslandState
    @ObservedObject var hoverModel = HoverModel.shared
    @ObservedObject var optionDrag = OptionDrag.shared
    var hoverIsland: Bool { (hoverModel.island || (optionDrag.overBar != nil && optionDrag.overBar == state.displayID)) && !state.expanded }
    @AppStorage("colRev") var colRev = 0
    @AppStorage("labelMain") var labelMain = true
    @AppStorage("appearance") var appearance = "dark"
    @ObservedObject var sysTheme = SystemTheme.shared
    var light: Bool { appearance == "system" && sysTheme.light }
    let toggle: () -> Void
    let hover: (Bool) -> Void
    var openPage: (PanelPage) -> Void = { _ in }

    var body: some View {
        // On a notched screen the collapsed island reaches into the notch so the two read as one shape.
        let attached = state.notchWidth > 0 && !state.expanded
        let collapsedW = attached ? state.collapsedWidth + state.notchWidth : state.collapsedWidth
        let w = state.expanded ? state.expandedWidth : collapsedW + 2 * state.peekExtra
        let h = state.expanded ? AppDelegate.expandedSize.height : state.barHeight + (state.peek?.height ?? 0)
        let radius: CGFloat = state.expanded ? 26 : state.peek != nil ? 16 : min(14, state.barHeight / 2.2)
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)

        VStack(spacing: 0) {
            VStack(spacing: 0) {
                TopBar(toggle: toggle, openPage: openPage)
                    .frame(width: state.expanded ? nil : collapsedW, height: state.barHeight + (state.expanded ? 2 : 0))
                if state.expanded && labelMain {
                    BandCaption(text: "Main bar", icon: "menubar.rectangle", color: Band.mainText).padding(.leading, 22).padding(.top, 0).padding(.bottom, 5)
                }
            }
            .background(state.expanded ? Band.main : Color.clear)
            if state.expanded {
                BandLine()
                HStack(spacing: 0) {
                    PanelView().frame(width: w - IslandState.volumeStrip)
                    VolumeStrip().frame(width: IslandState.volumeStrip)
                        .background(Color(white: 0.02))
                        .overlay(alignment: .leading) { BarColor.outline.color.opacity(0.85).frame(width: 1) }   // closes the strip on its left, like the divider lines
                }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.35, anchor: .top)),
                                            removal: .opacity.combined(with: .scale(scale: 0.5, anchor: .top))))
            } else if let p = state.peek {
                PeekRow(peek: p).frame(height: p.height)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .modifier(LightInvert(on: light))
        .frame(width: w, height: h, alignment: .top)
        .background(
            shape.fill(light ? Color(white: 0.94) : Color.black)
                .shadow(color: .black.opacity(state.expanded ? 0.6 : 0), radius: 22, y: 10)
        )
        // The outline is drawn ABOVE the panel's areas, so their backgrounds never cover it (the left and bottom edges used to vanish).
        .overlay {
            let _ = colRev
            // Resting anywhere on the island makes its outline glow brighter.
            shape.strokeBorder(BarColor.outline.color.opacity(hoverIsland ? 1 : 0.9), lineWidth: hoverIsland ? 2.2 : 1.6)
                .neon(BarColor.outline.color, hoverIsland ? 1 : 0.4)
                .flash(.outline)
                .animation(.easeOut(duration: 0.1), value: hoverIsland)
                .allowsHitTesting(false)
        }
        .clipShape(shape)
        .onHover { inside in HoverModel.shared.island = inside; hover(inside) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .focusEffectDisabled()
        .preferredColorScheme(.dark)
        .onReceive(DistributedNotificationCenter.default().publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))) { _ in
            DispatchQueue.main.async { SystemTheme.shared.light = Appearance.systemIsLight }
        }
    }
}

enum Appearance {
    static var systemIsLight: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") != "Dark" }
}

/// Light mode: the dark design is flipped (dark to light, white text to dark), keeping hues about the same.
struct LightInvert: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.colorInvert().hueRotation(.degrees(180)) } else { content }
    }
}
/// Pictures (artwork, app icons) are flipped back so they keep their real colours in light mode.
struct KeepColors: ViewModifier {
    @AppStorage("appearance") var appearance = "dark"
    func body(content: Content) -> some View {
        if appearance == "system" && Appearance.systemIsLight { content.colorInvert().hueRotation(.degrees(180)) } else { content }
    }
}

// MARK: - Top bar (always visible): spaces | notch | live status + chevron

struct TopBar: View {
    @EnvironmentObject var state: IslandState
    @EnvironmentObject var spaces: SpacesModel
    @EnvironmentObject var timer: TimerModel
    @EnvironmentObject var playing: NowPlayingModel
    @EnvironmentObject var sound: SoundModel
    @EnvironmentObject var focus: FocusModel
    @AppStorage("colRev") var colRev = 0
    let toggle: () -> Void
    var openPage: (PanelPage) -> Void = { _ in }

    var body: some View {
        let left = state.notchWidth > 0 ? state.leftDisplays : Int.max
        HStack(spacing: 0) {
            // Display 1 sits left of the notch, the others right of it. If the front app's menus would
            // run under the left side, every display moves right so no menu is ever covered.
            Group {
                if left > 0 {
                    SpacesStrip(first: 0, count: left)
                        .padding(state.notchWidth > 0 ? .trailing : .leading, state.notchWidth > 0 ? 18 : 14)
                } else { Color.clear }
            }
            .frame(width: state.expanded && state.notchWidth > 0 ? state.expandedLeft : state.leftWing,
                   alignment: state.notchWidth > 0 ? .trailing : .leading)
            if state.notchWidth > 0 { NotchButton(toggle: toggle).frame(width: state.notchWidth) }
            if state.notchWidth == 0 { Spacer(minLength: 0) }
            HStack(spacing: 8) {
                if state.notchWidth > 0 && left < spaces.displays.count {
                    SpacesStrip(first: left, count: nil)
                }
                // A focus workflow is running: show it on the bar until it's done.
                if let id = focus.active, let m = focus.modes.first(where: { $0.id == id }) {
                    HStack(spacing: 6) {
                        Image(systemName: m.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 20, height: 20).background(Circle().fill(accentGradient))
                            .symbolEffect(.pulse)
                        Text(m.name).font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).frame(maxWidth: 90, alignment: .leading)
                    }
                    .padding(.leading, 3).padding(.trailing, 9).frame(height: 24)
                    .background(Capsule().fill(accent.opacity(0.22)).overlay(Capsule().strokeBorder(accent.opacity(0.7), lineWidth: 1)))
                    .help("Running the \(m.name) focus workflow")
                    .transition(.scale.combined(with: .opacity))
                }
                if sound.micInUse {
                    Image(systemName: "mic.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Circle().fill(Color.orange))
                        .help("Microphone is on")
                }
                // One glowing box: [what's playing | arrow]. Left half opens its page, right half opens the panel.
                HStack(spacing: 0) {
                if let a = BarActivity.current(timerOn: timer.isActive, musicOn: playing.playing) {
                    Button { openPage(a.page) } label: {
                        Group {
                            if a == .timer {
                                Label(timer.display, systemImage: timer.mode == .timer ? "timer" : "stopwatch")
                                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(timer.finished ? .orange : BarColor.status.color)
                                    .lineLimit(1)
                            } else if a == .music {
                                // Closed bar: just the song's icon (its artwork, or a note), no name or wave.
                                Group {
                                    if let art = playing.artwork {
                                        Image(nsImage: art).resizable().scaledToFill()
                                            .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                            .modifier(KeepColors())
                                    } else {
                                        Image(systemName: "music.note").font(.system(size: 14, weight: .bold)).foregroundStyle(BarColor.status.color)
                                    }
                                }
                            } else {
                                BarClock()
                            }
                        }.padding(.horizontal, 9).frame(maxHeight: .infinity).contentShape(Rectangle())
                        .hoverLift("bar-status", BarColor.status.color)
                        .flash(.status)
                    }.buttonStyle(PressStyle()).help(a == .music ? "\(playing.title) · click to open Now Playing" : a == .timer ? "Click to open Clock" : "The time · click to open Clock")
                    Capsule().fill(BarColor.statusBox.color.opacity(0.45)).frame(width: 1, height: 14)
                }
                Button(action: toggle) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 17, weight: .heavy))
                        .rotationEffect(.degrees(state.expanded ? 180 : 0))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 40).frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .hoverLift("bar-arrow", BarColor.statusBox.color)
                }
                .buttonStyle(.plain)
                .help("Open Melcolm (⌃⌥Space)")
                }
                .frame(height: max(20, state.barHeight - 4))
                .background { BarBox(color: BarColor.statusBox.color).flash(.statusBox) }
            }
            .padding(state.notchWidth > 0 ? .leading : .trailing, state.notchWidth > 0 ? 18 : 10)
            .frame(maxWidth: .infinity, alignment: state.notchWidth > 0 ? .leading : .trailing)
        }
    }
}

/// One box per display: its desktop number, then the apps open in full-screen Spaces.
/// Whatever is showing on that display gets a glowing outline.
struct SpacesStrip: View {
    @EnvironmentObject var spaces: SpacesModel
    @EnvironmentObject var state: IslandState
    @AppStorage("indicatorStyle") var style = "glow"
    @AppStorage("showNumbers") var showNumbers = true
    @AppStorage("showAppIcons") var showIcons = true
    @AppStorage("iconClick") var iconClick = "app"
    @AppStorage("dimOthers") var dimOthers = false
    @AppStorage("colRev") var colRev = 0
    let dragOn = true   // dragging on the bar is always on
    @ObservedObject var drag = SpaceDragModel.shared
    @Namespace var ns
    var first = 0
    var count: Int? = nil

    var body: some View {
        let icon = state.iconSize
        let h = min(icon + 2 * Layout.cellPad, state.barHeight - 4)
        let all = spaces.displays
        let shown = Array(all.dropFirst(min(first, all.count)).prefix(count ?? all.count))
        HStack(spacing: Layout.chipGap) {
            ForEach(shown) { g in
                let desktops = Layout.desktops(g)
                let home = desktops.first { $0.id == g.currentID } ?? desktops.first
                HStack(spacing: 2) {
                    if let home { numberCell(g, home, on: home.id == g.currentID, icon: icon, h: h - 2) }
                    else { Color.clear.frame(width: Layout.numberCell(icon), height: h - 2) }
                    let fulls = Layout.fullscreens(g)
                    if !fulls.isEmpty {
                        Capsule().fill(BarColor.displayBox.color.opacity(0.35)).frame(width: 1, height: icon * 0.65)
                            .padding(.horizontal, 4)
                    }
                    let others = fulls.filter { $0.id != drag.dragging }
                    let slotK: Int? = { if case .slot(let d, let k)? = drag.target, d == g.id { return k }; return nil }()
                    ForEach(fulls, id: \.cellKey) { s in
                        let j = others.firstIndex(of: s)
                        appCell(g, s, on: s.id == g.currentID, icon: icon, h: h - 2)
                            // A bright dashed slot shows exactly where the dragged app will land.
                            .overlay(alignment: .leading) {
                                if let k = slotK, let j, j == k { dropSlot(h: h - 2).offset(x: -drag.slotW) }
                            }
                            .overlay(alignment: .trailing) {
                                if let k = slotK, let j, k == others.count, j == others.count - 1 { dropSlot(h: h - 2).offset(x: drag.slotW) }
                            }
                            .offset(x: drag.shift(s, in: g))
                            .zIndex(drag.dragging == s.id ? 2 : 0)
                            // Moving to another display: fade out at the pointer, grow into its new place.
                            .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.16)), removal: .identity))
                    }
                    // A display with no apps yet: the wide drop slot opens right beside its number.
                    if drag.dragging != nil, others.isEmpty { dropSlot(h: h - 2, active: slotK != nil) }
                }
                .padding(.horizontal, 8)
                // The group really gets wider (or narrower) while you drag, so the displays next to it are pushed
                // aside instead of the box being drawn over them.
                .frame(width: Layout.groupWidth(g, icon: icon, m: spaces) + drag.grow(g), height: h, alignment: .leading)
                .background(alignment: .leading) {
                    BarBox(color: BarColor.displayBox.color, strength: drag.target == .desktop(g.id) ? 2.2 : drag.target.map { Self.display(of: $0) == g.id } == true ? 2.0 : 0.7)
                        .frame(width: Layout.groupWidth(g, icon: icon, m: spaces) + drag.grow(g))
                        .flash(.displayBox)
                }
                .dragFrame("\(state.displayID):box-\(g.id)")
                .zIndex(g.spaces.contains { $0.id == drag.dragging } ? 2 : 0)
                .help("Display \(g.number)")
            }
        }
        .animation(SpaceDragModel.drop, value: spaces.displays)
    }

    /// The empty, dashed slot that opens between two apps while one is dragged over a display's bar slots.
    func dropSlot(h: CGFloat, active: Bool = true) -> some View {
        let r = RoundedRectangle(cornerRadius: 7, style: .continuous)
        // Calm, not glaring: a soft fill and a thin dashed outline. It is wide and tall enough to hit, without shouting.
        return r.fill(BarColor.space.color.opacity(active ? 0.26 : 0.1))
            .overlay(r.strokeBorder(Color.white.opacity(active ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3])))
            .neon(BarColor.space.color, active ? 0.7 : 0.2)
            .frame(width: max(30, drag.slotW - 8), height: h)   // exactly the cell height: stays INSIDE the group's own outline
            .frame(width: drag.slotW, height: h, alignment: .center)
            .allowsHitTesting(false)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    /// "Desktop 2: Safari, Notes" so every Space says what is on it.
    static func desktopHelp(_ g: DisplayGroup, _ home: SpaceItem, _ apps: [SpaceApp]) -> String {
        apps.isEmpty ? "Desktop \(g.number)" : "Desktop \(g.number): " + apps.prefix(4).map(\.name).joined(separator: ", ")
    }

    static func display(of t: SpaceDrop) -> String {
        switch t { case .desktop(let d): d; case .slot(let d, _): d }
    }

    /// One outline per display; it slides from cell to cell instead of vanishing and reappearing.
    func glow(_ on: Bool, _ display: String) -> some View {
        let r = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return ZStack {
            if on {
                let cyan = BarColor.space.color
                ZStack {
                    r.fill(LinearGradient(colors: [cyan.opacity(style == "box" ? 0.38 : 0.22), cyan.opacity(0.06)], startPoint: .top, endPoint: .bottom))
                    r.strokeBorder(cyan, lineWidth: 1.3).neon(cyan, style == "glow" ? 0.9 : 0.3)
                }
                .padding(.vertical, 0.5).padding(.horizontal, 0.5)
                .flash(.space)
                .matchedGeometryEffect(id: "glow-\(display)", in: ns)
            }
        }
    }

    func numberCell(_ g: DisplayGroup, _ home: SpaceItem, on: Bool, icon: CGFloat, h: CGFloat) -> some View {
        Button { spaces.switchTo(home) } label: {
            Group {
                if showNumbers {
                    Text("\(g.number)").font(.system(size: icon * 0.72, weight: .heavy, design: .rounded))
                        .foregroundStyle(on || drag.target == .desktop(g.id) ? .white : BarColor.number.color.opacity(0.9))
                        .flash(.number)
                        // Over a drop target the number sits ON the highlight: pure white with a dark edge so it always reads.
                        .shadow(color: drag.target == .desktop(g.id) ? .black.opacity(0.85) : .clear, radius: 1.5, y: 0.5)
                        .zIndex(2)
                } else {
                    Circle().fill(on ? .white : BarColor.number.color).frame(width: 8, height: 8)
                }
            }
            .scaleEffect(drag.target == .desktop(g.id) ? 1.15 : drag.dragging != nil ? 1.1 : 1)
            // Hovering a dragged app over the number opens the cell wide (neighbours move over), so the
            // "Desktop view" drop spot is big and clear.
            .frame(width: Layout.numberCell(icon) + (drag.target == .desktop(g.id) ? SpaceDragModel.desktopExtra : 0), height: h)
            .background(glow(on, g.id))
            .background {
                // Drop a dragged app here to take it out of full screen onto this desktop:
                // the desktop cell swells wide, fills bright and glows hard so it's obvious.
                if drag.target == .desktop(g.id) {
                    let r = RoundedRectangle(cornerRadius: 7, style: .continuous)
                    // A deep blue box (not the number's colour) so the white number on top stands out.
                    r.fill(Color(red: 0.04, green: 0.22, blue: 0.62).opacity(0.92))
                        .overlay(r.strokeBorder(BarColor.space.color, style: StrokeStyle(lineWidth: 2.5, dash: [4, 3])))
                        .neon(BarColor.space.color, 1.0)
                        .frame(height: h)   // same height as the cell, so it never pokes outside the group's outline
                        .transition(.opacity)
                }
            }
            .animation(SpaceDragModel.live, value: drag.target)
            .contentShape(Rectangle())
            .hoverLift("num-\(g.id)", BarColor.number.color, radius: 6)
            .dragFrame("\(state.displayID):num-\(g.id)")
        }
        .buttonStyle(PressStyle())
        .help(Self.desktopHelp(g, home, spaces.apps[home.id] ?? []))
    }

    func appCell(_ g: DisplayGroup, _ s: SpaceItem, on: Bool, icon: CGFloat, h: CGFloat) -> some View {
        let list = Array((spaces.apps[s.id] ?? []).prefix(2))
        let app = list.first
        let dim = dimOthers && !on
        let canDrag = dragOn && list.count <= 1 && !spaces.split.contains(s.id) && !SpaceMover.busy
        let lifted = drag.dragging == s.id
        return Button {
            if Date().timeIntervalSince(drag.droppedAt) < 0.35 { return }
            if let app, iconClick == "app" { spaces.focus(app, on: s) } else { spaces.switchTo(s) }
        } label: {
            Group {
                if showIcons, !list.isEmpty {
                    // Split view: both apps sit in the same highlighted box.
                    HStack(spacing: 3) {
                        // The icon always fits inside its highlight, so the outline is never covered.
                        let ic = max(14, min(icon, h - 3))
                        ForEach(list) { a in Image(nsImage: a.icon).resizable().interpolation(.high).frame(width: ic, height: ic) }
                    }
                } else {
                    Image(systemName: "rectangle.inset.filled").font(.system(size: icon * 0.6))
                        .foregroundStyle(.white.opacity(0.6)).frame(width: icon, height: icon)
                }
            }
            .opacity(dim ? 0.5 : 1).saturation(dim ? 0.4 : 1)
            .frame(width: Layout.iconCell(icon, apps: max(1, list.count)), height: h)
            .background(glow(on, g.id))
            .contentShape(Rectangle())
            .hoverLift("app-\(s.id)", BarColor.space.color, radius: 6)
            // Over a Space number the dragged app shrinks and turns see-through, so the number and its highlight stay readable.
            .scaleEffect(lifted ? (drag.overNumber ? 0.65 : 1.15) : 1)
            .opacity(lifted && drag.overNumber ? 0.6 : 1)
            .shadow(color: lifted ? BarColor.space.color.opacity(0.8) : .clear, radius: 8)
        }
        .buttonStyle(PressStyle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .global)
                .onChanged { v in
                    drag.begin(s.id, model: spaces, bar: state.displayID, at: v.startLocation)
                    drag.update(v.location, offset: CGSize(width: v.translation.width, height: max(-6, min(6, v.translation.height))), model: spaces)
                }
                .onEnded { _ in drag.end(model: spaces) },
            including: canDrag ? .all : .subviews)
        .help(list.isEmpty ? "Full-screen app" : list.map(\.name).joined(separator: " + "))
        // The drag offset is applied OUTSIDE the button: inside it, the button's press-shrink (0.92) scaled the offset too,
        // so the icon trailed the pointer by 8% of the distance. The cell's place is measured on the fixed frame after it,
        // which the offset never moves, so the icon's "natural" spot does not depend on where it is dragged.
        .offset(lifted ? drag.offset : .zero)
        .frame(width: Layout.iconCell(icon, apps: max(1, list.count)), height: h)
        .dragFrame("\(state.displayID):app-\(s.id)")
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.compactPage) var compact
    var body: some View {
        content.padding(.horizontal, compact ? 10 : 14).padding(.vertical, compact ? 6 : 14).frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.105))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
            )
    }
}

struct SettingsTab: View {
    /// The old pages: each one now a section inside a tab (their pictures live in SettingsVisuals).
    enum Section: String, CaseIterable { case notifications = "Notifications", general = "General", commands = "Commands", bar = "Bar", display = "Display on bar", spaces = "Spaces", dragging = "Dragging", mouse = "Mouse", hover = "Hover bar", panel = "Pages", pageBar = "Page bar", utility = "Utility Bar", focus = "Focus Workflows", feedback = "Feedback & Pop-ups", colors = "Colors", look = "Display", rules = "Master Rules", updates = "Update Log" }
    /// Seven tabs; most split into sub-tabs, each a clearly named section.
    enum Page: String, CaseIterable {
        case basics = "Basics", homeBar = "Home Bar", pages = "Pages", look = "Look", behavior = "Behavior", shortcuts = "Shortcuts", system = "System"
        var icon: String {
            switch self {
            case .basics: "star.fill"; case .homeBar: "menubar.rectangle"; case .pages: "square.grid.2x2.fill"; case .look: "paintpalette.fill"
            case .behavior: "cursorarrow.rays"; case .shortcuts: "command"; case .system: "gearshape.fill"
            }
        }
        /// The picture at the top of the tab, and what it says.
        var picture: (Section, String) {
            switch self {
            case .basics: (.bar, "The few settings most people change. Everything else is in the other tabs.")
            case .homeBar: (.spaces, "The bar you see before you hover: its size, displays, Spaces and what shows beside the arrow.")
            case .pages: (.panel, "Every page in one table: on Home, in Quick view, as a tab, on the utility bar.")
            case .look: (.colors, "How it all looks: colours, box style, the Space reminder, hints and the area names.")
            case .behavior: (.hover, "What happens when you hover, click, drag or get a pop-up.")
            case .shortcuts: (.commands, "Every keyboard shortcut in one place: change a key or turn one off.")
            case .system: (.general, "Open at login, what macOS has to allow, notifications, what's new, reset and quit.")
            }
        }
        /// Old saved names (and `-settingsPage` test values) still land on the right tab.
        static func from(_ raw: String) -> Page {
            if let p = Page(rawValue: raw) { return p }
            switch raw {
            case "Pre-hover Bar", "Main Bar", "Bar", "Spaces": return .homeBar
            case "Display & Colors", "Display on bar", "Colors", "Display", "Page bar", "Page Bar": return .look
            case "Utility Bar", "Focus Workflows": return .pages
            case "Mouse & Pop-ups", "Mouse", "Hover bar", "Feedback & Pop-ups", "Dragging": return .behavior
            case "Startup & Permissions", "Start up", "Open at login", "Permissions", "Notifications", "General": return .system
            case "Commands", "Keyboard Shortcuts": return .shortcuts
            default: return .basics
            }
        }
    }
    /// The sub-pages of a tab (empty when the tab is a single page).
    static func subs(_ p: Page) -> [String] {
        switch p {
        case .look: ["Colours", "Look", "Words"]
        case .behavior: ["Mouse", "Pop-ups", "Dragging"]
        case .system: ["Access", "Notifications", "What's new", "About"]
        default: []
        }
    }
    static func subIcon(_ s: String) -> String {
        switch s {
        case "Colours": "paintpalette.fill"; case "Look": "eye.fill"; case "Words": "text.bubble.fill"
        case "Mouse": "cursorarrow"; case "Pop-ups": "bubble.left.fill"; case "Dragging": "hand.draw.fill"
        case "Access": "lock.shield.fill"; case "Notifications": "bell.badge.fill"; case "What's new": "sparkles"
        default: "info.circle.fill"
        }
    }
    func openPage(_ g: Page, _ sub: String?) {
        page = g.rawValue; search = ""
        if let sub { Prefs.d.set(sub, forKey: "sub." + g.rawValue) }
        inPage = true
    }

    /// The main settings page: one wide bar per tab. A bar with sub-pages opens in place (one at a time) into big blocks, three to a row.
    @ViewBuilder var mainMenu: some View {
        VStack(spacing: 8) {
            ForEach(Page.allCases, id: \.self) { g in
                let subs = Self.subs(g), open = openBar == g.rawValue
                VStack(spacing: 8) {
                    Button {
                        if subs.isEmpty { openPage(g, nil) } else { withAnimation(.easeInOut(duration: 0.2)) { openBar = open ? "" : g.rawValue } }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: g.icon).font(.system(size: 20, weight: .bold)).frame(width: 30)
                            Text(g.rawValue).font(.system(size: 15, weight: .heavy))
                            Spacer()
                            Image(systemName: subs.isEmpty ? "chevron.right" : "chevron.down").font(.system(size: 12, weight: .bold))
                                .rotationEffect(.degrees(open ? 180 : 0))
                        }
                        .foregroundStyle(.white).padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 60)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(open ? AnyShapeStyle(accent) : AnyShapeStyle(Color(white: 0.15))))
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }.buttonStyle(PressStyle())
                    if open {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(subs, id: \.self) { s in
                                Button { openPage(g, s) } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: Self.subIcon(s)).font(.system(size: 20, weight: .bold))
                                        Text(s).font(.system(size: 12, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.75)
                                    }
                                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 78)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.15)))
                                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }.buttonStyle(PressStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    /// What the search box can find: a few words and the tab it's on.
    static let searchIndex: [(String, Page, String)] = [
        ("Show on every display", .homeBar, "Show on every display"), ("Height of the bar", .homeBar, "Height"), ("Icon size", .homeBar, "Icon size"),
        ("Space on screen: glow or box", .homeBar, "Space on screen"), ("Classic switching (slower, with animation)", .homeBar, "Classic switching (slower, with animation)"),
        ("Display numbers or dots", .homeBar, "Show display numbers (off = dots)"), ("App icons or plain boxes", .homeBar, "Show app icons (off = plain boxes)"),
        ("Other full-screen apps bright or dimmed", .homeBar, "Other full-screen apps"), ("Clicking an app icon", .homeBar, "Clicking an app icon"),
        ("Beside the arrow: timer, song or time", .homeBar, "Beside the arrow"),
        ("Colours of the bar: outlines, boxes, highlights", .look, "Colours"), ("Box style: outlined, soft, minimal", .look, "Box style"),
        ("Appearance: always dark or follow macOS", .look, "Appearance"), ("Reduce motion (no page sliding)", .look, "Reduce motion (no page sliding)"),
        ("Hints and small print: show or hide each hint", .look, "Hints and small print"), ("Fewer words on screen", .look, "Hints and small print"),
        ("Home tiles: show or hide a page", .pages, "Every page"), ("Quick view on Home", .pages, "Every page"), ("Page bar tabs: Notifications, Connections, Focus", .pages, "Every page"),
        ("Utility bar chips: sound, Wi-Fi, battery, keys", .pages, "Every page"), ("Order of pages (drag)", .pages, "Every page"),
        ("Space reminder (arrow keys switch Space)", .look, "Space reminder"), ("Area names: main bar, page bar, utility bar", .look, "Area names"),
        ("On hover: nothing, hover bar or whole panel", .behavior, "On hover"), ("Open the whole panel on hover", .behavior, "On hover"),
        ("Scroll to change Space", .behavior, "Scroll on the island to change Space"), ("Close when clicking elsewhere", .behavior, "Close when clicking elsewhere"),
        ("Hover bar: smart, summary, volume, shortcuts, music", .behavior, "Hover bar"), ("Hover bar shortcuts (your apps and links)", .behavior, "Hover bar"),
        ("Pop-ups: new song", .behavior, "A new song starts"), ("Pop-ups: sound output (AirPods, speakers)", .behavior, "Sound moves to AirPods or speakers"),
        ("Pop-ups: timer ends", .behavior, "The timer ends"), ("Pop-ups: charger", .behavior, "Charger plugged in or out"), ("Pop-ups: low battery", .behavior, "Battery gets low (20%, 10%)"),
        ("Pop-ups: Focus mode", .behavior, "A Focus mode starts or ends"), ("Pop-ups: Space switch", .behavior, "You switch Space (shows which)"),
        ("Pop-up: focus workflow completed", .behavior, "Pop-ups"), ("Pop-up: key pressed while keyboard is blocked", .behavior, "Pop-ups"),
        ("Hold a key and drag any window", .behavior, "drag.hold"), ("Key to hold: Option, Shift, Control, Command", .behavior, "drag.hold"),
        ("Snap circles and drop spots", .behavior, "drag.snap"), ("Split, triple and quad view", .behavior, "drag.snap"), ("Gaps between windows", .behavior, "drag.snap"),
        ("Drag apps on the bar", .behavior, "drag.bar"),
        ("Notifications: match System Settings", .system, "Which notifications show"), ("Notifications: choose which apps show", .system, "Which notifications show"),
        ("Open at login", .system, "Open at login"), ("Permissions: everything the app needs", .system, "Permissions"),
        ("Accessibility permission", .system, "perm.ax"), ("Full Disk Access permission (notifications)", .system, "perm.fda"),
        ("Screen Recording permission", .system, "perm.screen"), ("Chrome control permission (music)", .system, "perm.chrome"), ("Location permission (Wi-Fi names)", .system, "perm.loc"),
        ("Keyboard shortcuts (commands)", .shortcuts, "Keyboard shortcuts"),
        ("Update Log: what's new", .system, "Update Log"), ("Master Rules", .system, "Master Rules"), ("Reset all settings", .system, "Danger zone"), ("Quit Melcolm", .system, "Danger zone"),
    ]
    /// Which sub-tab holds a searchable setting, so a search jump opens the right one.
    static func selectSub(_ page: Page, _ anchor: String) {
        let sub: String?
        switch page {
        case .homeBar:
            sub = nil
            if anchor.hasPrefix("Classic switching") { Prefs.d.set(true, forKey: "advancedOpen") }
        case .look:
            sub = anchor == "Colours" ? "Colours" : ["Box style", "Space reminder", "Appearance", "Reduce motion (no page sliding)"].contains(anchor) ? "Look" : "Words"
        case .behavior:
            sub = anchor.hasPrefix("drag.") ? "Dragging"
                : ["Hover bar", "On hover", "Scroll on the island to change Space", "Close when clicking elsewhere"].contains(anchor) ? "Mouse" : "Pop-ups"
        case .system:
            sub = anchor == "Open at login" || anchor == "Permissions" || anchor.hasPrefix("perm.") ? "Access"
                : anchor == "Which notifications show" ? "Notifications" : anchor == "Update Log" ? "What's new" : "About"
        default: sub = nil
        }
        if let sub { UserDefaults.standard.set(sub, forKey: "sub." + page.rawValue) }
    }
    @AppStorage("settingsPage") var page = Page.basics.rawValue
    @AppStorage("settingsSearch") var search = ""
    @AppStorage("settingsInPage") var inPage = false
    @AppStorage("settingsOpenBar") var openBar = ""
    @AppStorage("aboutOpen") var aboutOpen = ""
    @AppStorage("confirmReset") var confirmReset = false
    @AppStorage("islandSize") var size = "large"
    @AppStorage("heightMode") var heightMode = "menu"
    @AppStorage("customHeight") var customHeight = 34.0
    @AppStorage("allDisplays") var allDisplays = false
    @AppStorage("barShowTimer") var barTimer = true
    @AppStorage("barShowMusic") var barMusic = true
    @AppStorage("indicatorStyle") var style = "glow"
    @AppStorage("showNumbers") var showNumbers = true
    @AppStorage("showAppIcons") var showIcons = true
    @AppStorage("maxIcons") var maxIcons = 4
    @AppStorage("iconClick") var iconClick = "app"
    @AppStorage("dimOthers") var dimOthers = false
    @AppStorage("classicSwitching") var classic = false
    @AppStorage("hoverToOpen") var hoverOpen = false
    @AppStorage("hoverPeek") var hoverPeek = true
    @AppStorage("liveActivities") var live = true
    @AppStorage("hiddenTiles") var hiddenTiles = ""
    @AppStorage("homePinned") var homePinned = ""
    @AppStorage("scrollSwitches") var scrollSwitch = true
    @AppStorage("closeOnClickOutside") var closeOutside = true
    @AppStorage("hotkeyToggle") var hkToggle = true

    var body: some View {
        VStack(spacing: 10) {
            let cur = Page.from(page)
            // Search every setting.
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                TextField("Search settings", text: $search).textFieldStyle(.plain).font(.system(size: 12))
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(white: 0.12))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1)))
            if !search.isEmpty {
                searchResults
            } else if !inPage {
                mainMenu
            } else {
                HintGate(.pictures) { SettingsVisual(page: cur.picture.0, titleOverride: cur.rawValue, captionOverride: cur.picture.1) }
                switch cur {
                case .basics: basicsTab
                case .homeBar: homeBarTab
                case .pages: pagesTab
                case .look: lookTab
                case .behavior: behaviorTab
                case .shortcuts: section("Keyboard shortcuts", "command", reset: []) { commandsPage }
                case .system: systemTab
                }
            }
            Text("Melcolm All-in-One Productivity · v2.70").font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .font(.system(size: 12))
        .toggleStyle(.switch).controlSize(.small)
    }

    /// One named block of a tab: a small heading (with its own Reset when it has settings to reset) over a card.
    func section<C: View>(_ title: String, _ icon: String, reset keys: [String] = [], @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(title.uppercased(), systemImage: icon).font(.system(size: 10, weight: .heavy)).kerning(0.7).foregroundStyle(.white.opacity(0.55))
                Spacer()
                if !keys.isEmpty {
                    Button { keys.forEach { Prefs.d.removeObject(forKey: $0) } } label: {
                        Text("Reset").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                    }.buttonStyle(.plain).help("Put this section back to how it started")
                }
            }.padding(.horizontal, 4)
            Card { VStack(alignment: .leading, spacing: 6) { content() } }
        }
        .jumpAnchor(title)
    }

    @ViewBuilder var searchResults: some View {
        let q = search.lowercased().split(separator: " ")
        let hits = Self.searchIndex.filter { item in q.allSatisfy { item.0.lowercased().contains($0) || item.1.rawValue.lowercased().contains($0) } }
        Card {
            VStack(alignment: .leading, spacing: 0) {
                if hits.isEmpty {
                    Text("Nothing matches \u{201C}\(search)\u{201D}.").font(.system(size: 12)).foregroundStyle(.secondary).padding(.vertical, 6)
                }
                ForEach(Array(hits.enumerated()), id: \.offset) { i, h in
                    if i > 0 { Hairline() }
                    Button { page = h.1.rawValue; search = ""; inPage = true; Self.selectSub(h.1, h.2); SettingsJump.shared.go(h.2) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: h.1.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(accent).frame(width: 18)
                            Text(h.0).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                            Spacer()
                            Text(h.1.rawValue).font(.system(size: 10.5)).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                        }.frame(minHeight: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: the seven tabs

    @AppStorage("advancedOpen") var advancedOpen = false

    /// A quiet "Advanced" row that opens the rarely used options under it.
    @ViewBuilder func advanced<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        Button { advancedOpen.toggle() } label: {
            HStack {
                Text("Advanced").font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(advancedOpen ? 90 : 0))
            }.foregroundStyle(.secondary).frame(minHeight: 28).contentShape(Rectangle())
        }.buttonStyle(.plain)
        if advancedOpen { content() }
    }

    /// One choice for what hovering does. It sets the two old switches, so nothing saved is lost.
    var hoverChoice: Binding<String> {
        Binding(get: { hoverOpen ? "panel" : hoverPeek ? "bar" : "off" },
                set: { v in hoverOpen = v == "panel"; if v != "panel" { hoverPeek = v == "bar" } })
    }
    @ViewBuilder var hoverChoiceRow: some View {
        row("On hover") {
            Picker("", selection: hoverChoice) { Text("Nothing").tag("off"); Text("Hover bar").tag("bar"); Text("Whole panel").tag("panel") }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
        }
    }

    /// The few settings most people change. Everything here is the same switch as in its own tab.
    @ViewBuilder var basicsTab: some View {
        section("Most used", "star.fill", reset: ["allDisplays", "islandSize", "hoverToOpen", "hoverPeek", "liveActivities"]) {
            row("Show on every display") { Toggle("", isOn: $allDisplays).labelsHidden() }
            row("Icon size") {
                Picker("", selection: $size) { Text("Small").tag("small"); Text("Medium").tag("medium"); Text("Large").tag("large") }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 200)
            }
            hoverChoiceRow
            row("Pop-ups under the bar") { Toggle("", isOn: $live).labelsHidden() }
            row("Open at login") { Toggle("", isOn: Binding(get: { LaunchAtLogin.isOn }, set: { LaunchAtLogin.set($0) })).labelsHidden() }
        }
        section("Looking for more?", "magnifyingglass") {
            Text("Use the Main settings button above, or type in the search box. Colours are in Look. Pop-ups and dragging are in Behavior. Permissions are in System.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder var homeBarTab: some View {
        section("Size and displays", "arrow.up.left.and.arrow.down.right", reset: ["islandSize", "heightMode", "customHeight", "allDisplays"]) { bar }
        section("Spaces", "square.stack.3d.up.fill", reset: ["indicatorStyle", "showNumbers", "showAppIcons", "dimOthers", "iconClick", "classicSwitching"]) { spacesPage }
        section("Beside the arrow", "chevron.up.circle.fill") { displayPage }
    }

    /// Everything about how it looks, in one place.
    @ViewBuilder var lookTab: some View {
        SubTabs(Page.look.rawValue, ["Colours", "Look", "Words"]) { sub in
            switch sub {
            case "Colours": section("Colours", "paintpalette.fill") { ColorsPage() }
            case "Look":
                section("Box style", "square.on.square", reset: ["boxStyle"]) { DisplayLookPage(part: "box") }
                section("Space reminder", "arrow.left.arrow.right", reset: ["showSpaceHint"]) { DisplayLookPage(part: "hint") }
                section("Appearance", "circle.lefthalf.filled", reset: ["reduceMotion", "appearance"]) {
                    row("Appearance") {
                        Picker("", selection: $appearancePref) { Text("Always dark").tag("dark"); Text("Follow macOS").tag("system") }.labelsHidden().frame(width: 160)
                    }
                    row("Reduce motion (no page sliding)") { Toggle("", isOn: $reduceMotionPref).labelsHidden() }
                }
            default:
                section("Hints and small print", "text.bubble.fill", reset: ["showSpaceHint", "hint.artwork", "hint.links", "hint.pictures", "hintsAutoHide"]) { HintSettings() }
                section("Area names", "textformat", reset: ["labelMain", "labelPageBar", "labelUtility"]) { DisplayLookPage(part: "names") }
            }
        }
    }

    @ViewBuilder var pagesTab: some View {
        section("Every page", "square.grid.2x2.fill", reset: ["hiddenTiles", "homePinned", "pageTabs", "utilityItems", "pageOrder"]) { pagesTable }
    }

    /// Mouse, hover, pop-ups and dragging: everything that happens when you act or something happens to you.
    @ViewBuilder var behaviorTab: some View {
        SubTabs(Page.behavior.rawValue, ["Mouse", "Pop-ups", "Dragging"]) { sub in
            switch sub {
            case "Mouse":
                section("Hover bar", "rectangle.bottomhalf.inset.filled", reset: ["hoverToOpen", "hoverPeek", "hoverBarMode", "pinnedPlayers"]) { hoverPage }
                section("Mouse", "cursorarrow", reset: ["scrollSwitches", "closeOnClickOutside"]) { mouse }
            case "Pop-ups":
                section("Pop-ups", "bubble.left.fill", reset: ["liveActivities", "popSong", "popOutput", "popTimer", "popCharge", "popBattery", "popFocus", "popSpace", "focusDonePopup", "keyBlockPopup"]) {
                    popupsPage
                    Hairline().padding(.vertical, 4)
                    FeedbackPage()
                }
            default:
                section("Hold & drag", "hand.draw.fill") { DraggingSettings(part: "Hold & drag") }
                section("Snap", "rectangle.split.2x2.fill") { DraggingSettings(part: "Snap") }
                section("On the bar", "menubar.rectangle") { DraggingSettings(part: "On the bar") }
            }
        }
    }

    /// Startup, permissions, notifications, what's new, rules, reset and quit.
    @ViewBuilder var systemTab: some View {
        SubTabs(Page.system.rawValue, ["Access", "Notifications", "What's new", "About"]) { sub in
        switch sub {
        case "Access":
            section("Startup", "power") { startupTab }
            section("Permissions", "lock.shield.fill") { PermissionsList() }
        case "Notifications": section("Which notifications show", "bell.badge.fill", reset: ["notifMode", "notifPick"]) { NotificationSettings() }
        case "What's new": section("What's new (Update Log)", "sparkles", reset: []) { UpdateLogPage() }
        default:
        section("Master Rules (always on)", "checkmark.shield.fill", reset: []) { MasterRulesPage() }
        section("About", "info.circle.fill") {
            row("Version") { Text("v2.70").foregroundStyle(.secondary) }
        }
        section("Danger zone", "exclamationmark.triangle.fill") {
            if confirmReset {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reset every setting? Your colours, pages, shortcuts and choices all go back to how they started. This can't be undone.")
                        .font(.system(size: 11.5)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Cancel") { confirmReset = false }.buttonStyle(.plain).foregroundStyle(.secondary)
                        Spacer()
                        Button { confirmReset = false; Prefs.reset() } label: {
                            Text("Reset everything").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(Color.red.opacity(0.8)))
                        }.buttonStyle(PressStyle())
                    }
                }.padding(.vertical, 4)
            } else {
                row("Reset all settings") { LinkButton("Reset…") { confirmReset = true } }
            }
            row("Quit Melcolm") { LinkButton("Quit") { NSApp.terminate(nil) } }
        }
        }
        }
    }

    /// A row that opens a long read (Update Log, Master Rules) right under it.
    @ViewBuilder func aboutRow<C: View>(_ title: String, _ id: String, @ViewBuilder _ content: () -> C) -> some View {
        Button { aboutOpen = aboutOpen == id ? "" : id } label: {
            HStack {
                Text(title).font(.system(size: 12.5, weight: .medium))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(aboutOpen == id ? 90 : 0))
            }.frame(minHeight: 30).contentShape(Rectangle())
        }.buttonStyle(.plain)
        if aboutOpen == id { content().padding(.bottom, 6) }
        Hairline()
    }

    @ViewBuilder var startupTab: some View {
        row("Open at login") { Toggle("", isOn: Binding(get: { LaunchAtLogin.isOn }, set: { LaunchAtLogin.set($0) })).labelsHidden() }
    }

    @ViewBuilder var bar: some View {
        row("Show on every display") { Toggle("", isOn: $allDisplays).labelsHidden() }
        row("Height") {
            Picker("", selection: $heightMode) { Text("Match menu bar").tag("menu"); Text("Custom").tag("custom") }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
        }
        if heightMode == "custom" {
            row("Custom height: \(Int(customHeight)) pt") { Slider(value: $customHeight, in: 22 ... 48, step: 1).frame(width: 200).tint(accent) }
        }
        row("Icon size") {
            Picker("", selection: $size) { Text("Small").tag("small"); Text("Medium").tag("medium"); Text("Large").tag("large") }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
        }
    }

    /// Beside the arrow: one smart spot, nothing to set. This just shows how it picks.
    @ViewBuilder var displayPage: some View {
        Text("One spot, nothing to set. It shows whatever matters right now. Click it to open its page.")
            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        ForEach([("timer", "A timer or stopwatch is running", "the timer"), ("music.note", "Music is playing", "the song"), ("clock", "Nothing is on", "the time")], id: \.0) { item in
            HStack(spacing: 8) {
                Image(systemName: item.0).font(.system(size: 11, weight: .bold)).foregroundStyle(accent).frame(width: 18)
                Text(item.1).font(.system(size: 12.5, weight: .medium))
                Spacer()
                Text(item.2).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.05)))
        }
    }

    @AppStorage("utilityItems") var utilityRaw = "sound,network,brightness,batteries"

    @AppStorage("pageTabs") var pageTabs = PanelPage.defaultTabs

    /// Settings > Pages: every page once, with where it shows. Drag ≡ to change the order.
    @ViewBuilder var pagesTable: some View {
        let pins = PanelPage.pinned(homePinned)
        let tabs = Set(PanelPage.tabs(pageTabs))
        let chips = Set(utilityRaw.split(separator: ",").map(String.init))
        let hidden = Set(hiddenTiles.split(separator: ",").map(String.init))
        HStack(spacing: 0) {
            Text("PAGE").frame(maxWidth: .infinity, alignment: .leading)
            Text("HOME").frame(width: 48); Text("QUICK \(pins.count)/\(PanelPage.maxPinned)").frame(width: 56); Text("TAB").frame(width: 48); Text("UTILITY").frame(width: 52)
        }.font(.system(size: 9, weight: .heavy)).foregroundStyle(.secondary)
        pageRow(.home, title: "Home", drag: false) {
            lock; lock; lock; Color.clear.frame(width: 52, height: 1)
        }
        pageRow(.notifications, title: "Notifications", drag: false) {
            Color.clear.frame(width: 48, height: 1); Color.clear.frame(width: 56, height: 1)
            tick(tabs.contains(.notifications)) { setTab(.notifications, $0, tabs) }.frame(width: 48)
            Color.clear.frame(width: 52, height: 1)
        }
        ForEach(PanelPage.listed, id: \.self) { t in
            pageRow(t, title: t.tabTitle, drag: true) {
                tick(!hidden.contains(t.rawValue)) { show in
                    var set = hidden; if show { set.remove(t.rawValue) } else { set.insert(t.rawValue) }
                    hiddenTiles = set.sorted().joined(separator: ",")
                }.frame(width: 48)
                tick(pins.contains(t)) { on in
                    var l = pins.filter { $0 != t }; if on { l.append(t) }
                    homePinned = l.prefix(PanelPage.maxPinned).map(\.rawValue).joined(separator: ",")
                }.disabled(!pins.contains(t) && pins.count >= PanelPage.maxPinned).frame(width: 56)
                tick(tabs.contains(t)) { setTab(t, $0, tabs) }.frame(width: 48)
                tick(chips.contains(t.rawValue)) { v in
                    var set = chips; if v { set.insert(t.rawValue) } else { set.remove(t.rawValue) }
                    utilityRaw = PanelPage.listed.filter { set.contains($0.rawValue) }.map(\.rawValue).joined(separator: ",")
                }.frame(width: 52)
            }
        }
        Text("HOME: a button on Home · QUICK: the page open on Home (up to 3) · TAB: in the page bar · UTILITY: a chip at the bottom. Home is always first in the page bar.")
            .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
    }
    var lock: some View { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary).frame(width: 48) }
    func setTab(_ p: PanelPage, _ on: Bool, _ cur: Set<PanelPage>) {
        var set = cur; if on { set.insert(p) } else { set.remove(p) }
        pageTabs = PanelPage.tabCandidates.filter(set.contains).map(\.rawValue).joined(separator: ",")
    }
    /// A small round tick: easier to scan in a table than four switches per row.
    func tick(_ on: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Button { set(!on) } label: {
            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .semibold))
                .foregroundStyle(on ? AnyShapeStyle(accent) : AnyShapeStyle(Color.white.opacity(0.25)))
                .frame(width: 30, height: 26).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
    func pageRow<C: View>(_ p: PanelPage, title: String, drag: Bool, @ViewBuilder _ cells: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary).opacity(drag ? 1 : 0).frame(width: 12)
                    Image(systemName: p == .notifications ? "bell.fill" : p == .home ? "house.fill" : p.icon).font(.system(size: 11, weight: .bold))
                        .foregroundStyle(p == .home ? AnyShapeStyle(Color.white) : AnyShapeStyle(LinearGradient(colors: p.tint, startPoint: .topLeading, endPoint: .bottomTrailing))).frame(width: 18)
                    Text(title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                }.frame(maxWidth: .infinity, alignment: .leading)
                cells()
            }.frame(minHeight: 30).contentShape(Rectangle())
            Hairline().padding(.top, 3)
        }
        .modifier(PageDrag(page: drag ? p : nil, order: $pageOrder))
    }

    @ViewBuilder var spacesPage: some View {
        row("Space on screen") {
            Picker("", selection: $style) { Text("Glow").tag("glow"); Text("Box").tag("box") }
                .pickerStyle(.segmented).labelsHidden().frame(width: 140)
        }
        row("Show display numbers (off = dots)") { Toggle("", isOn: $showNumbers).labelsHidden() }
        row("Show app icons (off = plain boxes)") { Toggle("", isOn: $showIcons).labelsHidden() }
        row("Other full-screen apps") {
            Picker("", selection: $dimOthers) { Text("Bright").tag(false); Text("Dimmed").tag(true) }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
        }
        row("Clicking an app icon") {
            Picker("", selection: $iconClick) { Text("Opens the app").tag("app"); Text("Goes to Space").tag("space") }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
        }
        advanced {
            row("Classic switching (slower, with animation)") { Toggle("", isOn: $classic).labelsHidden() }
            if !classic && !FastSwitch.available {
                HStack(alignment: .top, spacing: 8) {
                    Text("Fast switching needs a trackpad Space swipe turned on, so classic switching is being used for now.")
                        .font(.system(size: 10.5)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    LinkButton("Trackpad…") { SystemModel.open("com.apple.Trackpad-Settings.extension") }
                }
            }
        }
    }

    @ViewBuilder var mouse: some View {
        row("Scroll on the island to change Space") { Toggle("", isOn: $scrollSwitch).labelsHidden() }
        row("Close when clicking elsewhere") { Toggle("", isOn: $closeOutside).labelsHidden() }
    }

    @AppStorage("reduceMotion") var reduceMotionPref = false
    @AppStorage("appearance") var appearancePref = "dark"
    @AppStorage("hoverBarMode") var hoverMode = "smart"
    @AppStorage("popSong") var popSong = true
    @AppStorage("popOutput") var popOutput = true
    @AppStorage("popTimer") var popTimer = true
    @AppStorage("popCharge") var popCharge = true
    @AppStorage("popBattery") var popBattery = true
    @AppStorage("popFocus") var popFocus = true
    @AppStorage("popSpace") var popSpace = false
    @AppStorage("shortcuts") var shortcutsRaw = ""
    @AppStorage("pinnedPlayers") var pinnedPlayers = ""
    @AppStorage("draftShortcutName") var newName = ""
    @AppStorage("draftShortcutTarget") var newTarget = ""

    @ViewBuilder var hoverPage: some View {
        hoverChoiceRow
        if !hoverOpen && hoverPeek { hoverBarOptions }
    }

    @ViewBuilder var hoverBarOptions: some View {
        row("Shows") {
            Picker("", selection: $hoverMode) {
                Text("Smart").tag("smart"); Divider()
                Text("Summary").tag("summary"); Text("Volume + Brightness").tag("volumeBrightness")
                Text("Shortcuts").tag("shortcuts"); Text("Music controls").tag("media")
            }.labelsHidden().frame(width: 200)
        }
        Text(hoverHelp).font(.system(size: 10.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        row("Favourite players (shown first)") {
            TextField("e.g. Spotify, Chrome", text: $pinnedPlayers).textFieldStyle(.roundedBorder).frame(width: 200)
        }
        if hoverMode == "shortcuts" {
            sectionLabel("Shortcuts")
            let items = Shortcut.parse(shortcutsRaw)
            ForEach(Array(items.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 8) {
                    s.icon.frame(width: 16, height: 16)
                    Text(s.name).fontWeight(.semibold)
                    Text(s.target).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button { var l = items; l.remove(at: i); save(l) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.red.opacity(0.85)) }
                        .buttonStyle(.plain).help("Remove")
                }
            }
            HStack(spacing: 6) {
                TextField("Name", text: $newName).textFieldStyle(.roundedBorder).frame(width: 90)
                TextField("Link or app name (e.g. https://chatgpt.com or Notes)", text: $newTarget).textFieldStyle(.roundedBorder)
                Button { add() } label: { Image(systemName: "plus.circle.fill").foregroundStyle(accent) }
                    .buttonStyle(.plain).disabled(newName.isEmpty || newTarget.isEmpty)
            }.onSubmit(add)
        }
    }

    /// Every pop-up under the bar, in one list (the two screen pop-ups follow, with pictures).
    @ViewBuilder var popupsPage: some View {
        row("Pop-ups under the bar") { Toggle("", isOn: $live).labelsHidden() }
        Group {
            sectionLabel("Music and sound")
            row("A new song starts") { Toggle("", isOn: $popSong).labelsHidden() }
            row("Sound moves to AirPods or speakers") { Toggle("", isOn: $popOutput).labelsHidden() }
            sectionLabel("Power and timers")
            row("The timer ends") { Toggle("", isOn: $popTimer).labelsHidden() }
            row("Charger plugged in or out") { Toggle("", isOn: $popCharge).labelsHidden() }
            row("Battery gets low (20%, 10%)") { Toggle("", isOn: $popBattery).labelsHidden() }
            sectionLabel("Focus and Spaces")
            row("A Focus mode starts or ends") { Toggle("", isOn: $popFocus).labelsHidden() }
            row("You switch Space (shows which)") { Toggle("", isOn: $popSpace).labelsHidden() }
        }.disabled(!live).opacity(live ? 1 : 0.45)
    }

    var hoverHelp: String {
        switch hoverMode {
        case "volumeBrightness": "Volume on the left half, brightness on the right. Click or drag either one."
        case "shortcuts": "Your own apps and links, one click each."
        case "media": "The current song with Previous, Play and Next."
        case "smart": "Music controls while a song plays, otherwise one line with the timer, or battery and output."
        default: "One line: the timer, the song, or battery and output."
        }
    }
    func save(_ l: [Shortcut]) { shortcutsRaw = l.map { "\($0.name)|\($0.target)" }.joined(separator: "\n") }
    func add() {
        guard !newName.isEmpty, !newTarget.isEmpty else { return }
        save(Shortcut.parse(shortcutsRaw) + [Shortcut(name: newName, target: newTarget)])
        newName = ""; newTarget = ""
    }

    @AppStorage("cmdMods") var cmdMods = "ctrlOpt"

    @ViewBuilder var commandsPage: some View {
        ForEach(Hotkeys.commands) { c in CommandRow(c: c) }
        Text("While the panel is open: Esc goes back · Space plays/pauses · ↑↓ volume · ← → change Space · , opens Settings")
            .font(.system(size: 10.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        row("Mission Control shortcuts") { LinkButton("Keyboard Shortcuts…") { SystemModel.open("com.apple.Keyboard-Settings.extension") } }
    }

    func row<C: View>(_ title: String, drag: PanelPage? = nil, pic: PanelPage? = nil, @ViewBuilder _ control: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack {
                if drag != nil {
                    Image(systemName: "line.3.horizontal").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 16).help("Drag to reorder")
                }
                Text(title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if let pg = drag ?? pic { PagePicture(page: pg) }
                control()
            }.frame(minHeight: 30).contentShape(Rectangle())
            Hairline().padding(.top, 6)
        }
        .jumpAnchor(title)
        .modifier(PageDrag(page: drag, order: $pageOrder))
    }
    @AppStorage("pageOrder") var pageOrder = ""
}

struct Pill: View {
    let title: String; var filled = false; let action: () -> Void
    init(_ title: String, filled: Bool = false, action: @escaping () -> Void) { self.title = title; self.filled = filled; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(filled ? AnyShapeStyle(accent) : AnyShapeStyle(.white.opacity(0.1))))
                .foregroundStyle(filled ? .white : .white)
        }.buttonStyle(.plain)
    }
}

struct LinkButton: View {
    let title: String; let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(accent) }.buttonStyle(.plain)
    }
}

/// The little row that drops under the bar for a moment: song change, volume, new output, hover summary.
/// The big drop banner shown under the bar while a full-screen app is dragged: two clearly outlined zones,
/// the one under the pointer lit up, and one plain sentence about what letting go will do.
struct DropBanner: View {
    let peek: IslandState.Peek
    var body: some View {
        let hot = BarColor.space.color
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                zone("Desktop view", "rectangle.on.rectangle", on: peek.drop == .desktop, color: hot)
                zone("Bar slot", "rectangle.split.3x1", on: peek.drop == .slot, color: hot)
            }
            Text(peek.text).font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func zone(_ title: String, _ icon: String, on: Bool, color: Color) -> some View {
        let r = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
            Text(title).font(.system(size: 12, weight: .heavy))
        }
        .foregroundStyle(on ? .white : .white.opacity(0.45))
        .frame(maxWidth: .infinity, minHeight: 30)
        .background(r.fill(on ? color.opacity(0.35) : Color.white.opacity(0.05)))
        .overlay(r.strokeBorder(on ? Color.white : Color.white.opacity(0.25), style: StrokeStyle(lineWidth: on ? 2.2 : 1.2, dash: on ? [] : [4, 3])))
        .shadow(color: on ? color.opacity(0.9) : .clear, radius: 7)
        .scaleEffect(on ? 1.04 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: on)
    }
}

struct PeekRow: View {
    let peek: IslandState.Peek
    var body: some View {
        switch peek.kind {
        case .drop: DropBanner(peek: peek)
        case .volumeBrightness: VolumeBrightnessBar()
        case .shortcuts: ShortcutsBar()
        case .media: MediaBar()
        case .text: textRow
        }
    }

    var textRow: some View {
        HStack(spacing: 8) {
            // Every pop-up looks the same: a small rounded badge, then one line.
            Group {
                if let art = peek.image { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill) }
                else { Image(systemName: peek.icon).font(.system(size: 10, weight: .bold)).foregroundStyle(.white) }
            }
            .frame(width: 18, height: 18).background(accent).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            if let v = peek.value {
                GeometryReader { g in
                    Capsule().fill(.white.opacity(0.15)).overlay(alignment: .leading) {
                        Capsule().fill(accent).frame(width: g.size.width * v)
                    }
                }.frame(height: 4)
                Text("\(Int(v * 100))%").font(.system(size: 10, weight: .semibold).monospacedDigit()).frame(width: 32)
            } else {
                Text(peek.text).font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .foregroundStyle(.white.opacity(0.9))
    }
}

// MARK: - Hover bar modes

/// A thin slider you can click or drag. Scrolling over it nudges it too.
struct MiniSlider: View {
    let icon: String; let value: Double; let set: (Double) -> Void
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(accent).frame(width: 16)
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: max(6, g.size.width * value)) }
                    .frame(height: 6).frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { set(min(1, max(0, $0.location.x / g.size.width))) })
            }
            Text("\(Int(value * 100))%").font(.system(size: 10, weight: .semibold).monospacedDigit()).frame(width: 32, alignment: .trailing)
        }
    }
}

/// Volume on one half, brightness on the other.
struct VolumeBrightnessBar: View {
    @EnvironmentObject var sound: SoundModel
    @EnvironmentObject var system: SystemModel
    var body: some View {
        HStack(spacing: 16) {
            MiniSlider(icon: sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", value: sound.volume) { sound.setVolume($0) }
            if let b = system.brightness {
                MiniSlider(icon: "sun.max.fill", value: b) { system.setBrightness($0) }
            } else {
                Label("Brightness: built-in screen only", systemImage: "sun.max.fill").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 16).foregroundStyle(.white.opacity(0.9))
        .onAppear { system.refresh() }
    }
}

/// Your own apps and links, one click each. Set them in Settings ▸ Hover bar.
struct ShortcutsBar: View {
    @AppStorage("shortcuts") var raw = ""
    var body: some View {
        HStack(spacing: 8) {
            ForEach(Shortcut.parse(raw)) { s in
                Button { s.open() } label: {
                    HStack(spacing: 5) {
                        s.icon.frame(width: 16, height: 16)
                        Text(s.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    }
                    .padding(.horizontal, 9).frame(height: 26)
                    .background(Capsule().fill(.white.opacity(0.1)))
                }.buttonStyle(PressStyle()).help(s.target)
            }
            if Shortcut.parse(raw).isEmpty {
                Text("Add apps and links in Settings ▸ Mouse & Pop-ups").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12).foregroundStyle(.white.opacity(0.92))
    }
}

/// A fixed vertical volume bar on the right edge of the open panel: drag or click it, or scroll over it.
struct VolumeStrip: View {
    @EnvironmentObject var sound: SoundModel
    var body: some View {
        VStack(spacing: 7) {
            Button { sound.toggleMute() } label: {
                Image(systemName: sound.muted || sound.volume == 0 ? "speaker.slash.fill" : sound.volume < 0.4 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.85)).frame(width: 22, height: 18)
            }.buttonStyle(PressStyle()).help("Mute")
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(sound.muted ? AnyShapeStyle(Color.gray) : AnyShapeStyle(accentGradient))
                        .frame(height: max(9, g.size.height * (sound.muted ? 0 : sound.volume)))
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(BarColor.outline.color.opacity(0.9), lineWidth: 1.2))   // clear start and end, all four sides
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    guard g.size.height > 1 else { return }
                    sound.setVolume(min(1, max(0, 1 - v.location.y / g.size.height)))
                })
            }.frame(width: 12)
            Text("\(Int((sound.volume * 100).rounded()))").font(.system(size: 8.5, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12).frame(maxHeight: .infinity)
        .help("Volume: drag, or scroll over it")
    }
}

/// The current track with Previous / Play / Next.
struct MediaBar: View {
    @EnvironmentObject var playing: NowPlayingModel
    var body: some View {
        let cards = playing.hoverCards
        VStack(spacing: 0) {
            if cards.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "music.note").foregroundStyle(accent).frame(width: 24, height: 24)
                    Text("Not playing").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    MediaButton(icon: "backward.fill") { playing.previous() }
                    MediaButton(icon: "play.fill") { playing.playPause() }
                    MediaButton(icon: "forward.fill") { playing.next() }
                }.padding(.horizontal, 14).frame(height: 40)
            }
            // Everything that is playing, each with its own controls.
            ForEach(cards) { c in MediaBarRow(card: c) }
        }
        .foregroundStyle(.white.opacity(0.92))
    }
}

/// One player in the hover bar: artwork with the logo of its app, name, and its own controls.
struct MediaBarRow: View {
    let card: NowPlayingModel.MediaCard
    var body: some View {
        HStack(spacing: 10) {
            Button(action: card.open) {
                Group {
                    if let a = card.art { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill) }
                    else if let i = card.icon { Image(nsImage: i).resizable().padding(2) }
                    else { Image(systemName: "music.note").foregroundStyle(accent) }
                }.modifier(KeepColors()).frame(width: 26, height: 26).clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(alignment: .bottomTrailing) {
                        if card.art != nil, let i = card.icon { Image(nsImage: i).resizable().frame(width: 13, height: 13).offset(x: 4, y: 4) }
                    }
            }.buttonStyle(PressStyle()).help("Open \(card.subtitle)")
            VStack(alignment: .leading, spacing: 0) {
                Text(card.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(card.subtitle).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            MediaButton(icon: "backward.fill", action: card.prev)
            MediaButton(icon: card.playing ? "pause.fill" : "play.fill", action: card.play)
            MediaButton(icon: "forward.fill", action: card.next)
        }
        .padding(.horizontal, 14).frame(height: 40)
    }
}

/// One shortcut: "Name|https://link" or "Name|App Name".
struct Shortcut: Identifiable {
    let name: String; let target: String
    var id: String { name + target }
    var isLink: Bool { target.contains("://") || target.hasPrefix("www.") }
    var url: URL? {
        if isLink { return URL(string: target.hasPrefix("www.") ? "https://" + target : target) }
        for dir in ["/Applications", "/System/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            let p = "\(dir)/\(target).app"
            if FileManager.default.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
        }
        return nil
    }
    @ViewBuilder var icon: some View {
        if !isLink, let u = url { Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable() }
        else { Image(systemName: isLink ? "globe" : "app.dashed").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent) }
    }
    func open() { if let u = url { NSWorkspace.shared.open(u); openedOutside() } }

    static func parse(_ raw: String) -> [Shortcut] {
        raw.split(separator: "\n").compactMap { line in
            let p = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count == 2, !p[0].isEmpty, !p[1].isEmpty else { return nil }
            return Shortcut(name: p[0], target: p[1])
        }
    }
}

/// Records the next key combination you press (used by "Custom hotkey").
final class HotkeyRecorder: ObservableObject {
    @Published var recording = false
    @Published var saved = ""
    private var monitor: Any?, clickMonitor: Any?, globalClick: Any?
    func start(_ done: @escaping (Hotkeys.Custom) -> Void) {
        stop(); recording = true; saved = ""
        Hotkeys.setPaused(true)
        // A click anywhere cancels; a key sets the hotkey.
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
            DispatchQueue.main.async { self?.stop() }
            return e
        }
        globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async { self?.stop() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if e.keyCode == 53 { self.stop(); return nil }                      // Esc cancels
            let f = e.modifierFlags.intersection([.command, .option, .control, .shift])
            let isFn = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90].contains(Int(e.keyCode))
            guard !f.isEmpty || isFn else { NSSound.beep(); return nil }        // a plain letter would break typing
            let h = Hotkeys.Custom(code: UInt32(e.keyCode), mods: Hotkeys.carbon(f),
                                   label: Hotkeys.label(code: UInt32(e.keyCode), flags: f, chars: e.charactersIgnoringModifiers))
            self.stop(); self.saved = h.label; done(h)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.saved = "" }
            return nil
        }
    }
    func stop() {
        // Only the row that was recording may turn the hotkeys back on (every row owns a recorder, and they all call stop() when they go away).
        let was = recording
        recording = false
        for m in [monitor, clickMonitor, globalClick] { if let m { NSEvent.removeMonitor(m) } }
        monitor = nil; clickMonitor = nil; globalClick = nil
        if was { Hotkeys.setPaused(false) }
    }
    deinit { stop() }
}

/// One command: its name, a small picture of what it does, and ONE trigger: a custom hotkey, a double-tap, or off.
struct CommandRow: View {
    let c: Hotkeys.Command
    @AppStorage var hk: String
    @AppStorage var on: Bool
    @AppStorage var dbl: String
    @StateObject private var rec = HotkeyRecorder()
    init(c: Hotkeys.Command) {
        self.c = c
        _hk = AppStorage(wrappedValue: "", Hotkeys.hkKey(c.id))
        _on = AppStorage(wrappedValue: c.on, Hotkeys.onKey(c.id))
        _dbl = AppStorage(wrappedValue: "Off", DoubleTap.prefKey(c.id))
    }

    func record() {
        rec.start { h in hk = h.stored; on = true; dbl = "Off" }
    }

    /// "off", "hk" (the saved custom hotkey), "rec" (record a new one) or "dbl:Right ⌘": exactly one is true at a time.
    var trigger: Binding<String> {
        Binding(get: { dbl != "Off" ? "dbl:\(dbl)" : on && !hk.isEmpty ? "hk" : "off" },
                set: { v in
                    if v == "off" { on = false; dbl = "Off" }
                    else if v == "rec" { record() }
                    else if v == "hk" { on = true; dbl = "Off" }
                    else if v.hasPrefix("dbl:") { dbl = String(v.dropFirst(4)); on = false }
                })
    }

    /// The two Space commands are fixed to the plain arrow keys while the bar is open.
    var note: String? { c.id == "spaceNext" ? "→ while the bar is open" : c.id == "spacePrev" ? "← while the bar is open" : nil }
    @ObservedObject var fixedNote = FixedKeyNote.shared

    var body: some View {
        if c.fixed { fixedBody } else { normalBody }
    }

    /// Next / Previous Space: always → / ←. Clicking the key explains that it can't be changed.
    var fixedBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                    if let note { Text(note).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1) }
                }.frame(width: 160, alignment: .leading)
                Spacer(minLength: 0)
                CommandPicture(id: c.id)
                Spacer(minLength: 0)
                Button { fixedNote.show(c.id) } label: {
                    HStack(spacing: 6) {
                        Text(c.id == "spaceNext" ? "→" : "←").font(.system(size: 13, weight: .heavy, design: .rounded))
                            .frame(width: 28, height: 20)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1)))
                        Text(c.id == "spaceNext" ? "Right arrow" : "Left arrow").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
                        Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(width: 140, height: 24, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(PressStyle()).help("Fixed: can't be changed")
            }.frame(minHeight: 30)
            if fixedNote.id == c.id {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("These are fixed").font(.system(size: 12, weight: .heavy))
                        Text("← and → always change Space while the bar is open. You can't change these keys.")
                            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(accent.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(accent, lineWidth: 1.2)))
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .onTapGesture { fixedNote.hide() }
            }
            Hairline().padding(.top, 6)
        }
    }

    var normalBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                    if let note { Text(note).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1) }
                }.frame(width: 160, alignment: .leading)
                Spacer(minLength: 0)
                CommandPicture(id: c.id)
                Spacer(minLength: 0)
                if rec.recording {
                    Button { rec.stop() } label: {
                        Text("Press keys · click to cancel").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.7).frame(width: 140, height: 22).background(RoundedRectangle(cornerRadius: 6).fill(accent))
                    }.buttonStyle(.plain)
                } else if !rec.saved.isEmpty {
                    Label("Hotkey saved · \(rec.saved)", systemImage: "checkmark.circle.fill").font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.green).lineLimit(1).minimumScaleFactor(0.7).frame(width: 140, height: 22)
                } else {
                    Picker("", selection: trigger) {
                        Text("Off").tag("off")
                        Divider()
                        if on, let h = Hotkeys.Custom(hk) { Text(h.label).tag("hk") }
                        Text("Custom hotkey…").tag("rec")
                        Divider()
                        ForEach(DoubleTap.keys, id: \.label) { Text("Double-tap \($0.label)").tag("dbl:\($0.label)") }
                    }.labelsHidden().frame(width: 140)
                }
            }.frame(minHeight: 30)
            Hairline().padding(.top, 6)
        }
    }
}

/// The "These are fixed" note under Next / Previous Space. Goes away by itself after a few seconds.
final class FixedKeyNote: ObservableObject {
    static let shared = FixedKeyNote()
    @Published var id = ""
    private var token = 0
    func show(_ id: String) {
        token += 1; let t = token
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { self.id = id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in if self?.token == t { self?.hide() } }
    }
    func hide() { withAnimation(.easeOut(duration: 0.2)) { id = "" } }
}

/// A tiny drawing of what a command does, in the middle of its row.
struct CommandPicture: View {
    let id: String
    func box(_ lit: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(lit ? accent : Color.white.opacity(0.22)).frame(width: 11, height: 11)
    }
    func glyph(_ n: String, _ c: Color = .white) -> some View { Image(systemName: n).font(.system(size: 11, weight: .bold)).foregroundStyle(c) }
    var body: some View {
        HStack(spacing: 5) {
            switch id {
            case "toggle":
                Capsule().fill(.white.opacity(0.3)).frame(width: 22, height: 7); glyph("arrow.up.and.down", accent)
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.22)).frame(width: 22, height: 11)
            case "play": glyph("play.fill"); glyph("pause.fill", .white.opacity(0.6))
            case "next": glyph("music.note", .white.opacity(0.6)); glyph("forward.fill", accent)
            case "prev": glyph("backward.fill", accent); glyph("music.note", .white.opacity(0.6))
            case "volUp": glyph("speaker.wave.1.fill", .white.opacity(0.6)); glyph("plus", accent); glyph("speaker.wave.3.fill")
            case "volDown": glyph("speaker.wave.3.fill", .white.opacity(0.6)); glyph("minus", accent); glyph("speaker.wave.1.fill")
            case "mute": glyph("speaker.wave.2.fill", .white.opacity(0.6)); glyph("arrow.right", accent); glyph("speaker.slash.fill")
            case "settings": glyph("gearshape.fill", accent); glyph("arrow.right", .white.opacity(0.6)); glyph("slider.horizontal.3")
            case "spaceNext": box(); box(true); glyph("arrow.right", accent); box()
            case "spacePrev": box(); glyph("arrow.left", accent); box(true); box()
            default: glyph("keyboard")
            }
        }
        .frame(width: 92, height: 24)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(white: 0.13)))
    }
}


/// The notch itself is the open button: a soft glowing outline hugs its edge, brighter on hover.
struct NotchButton: View {
    @EnvironmentObject var state: IslandState
    let toggle: () -> Void
    @AppStorage("notchHover") var hot = false
    @AppStorage("colRev") var colRev = 0

    var body: some View {
        let accent = BarColor.notch.color
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
        Button(action: toggle) {
            shape.fill(Color.black)
                .overlay(shape.strokeBorder(LinearGradient(colors: [accent.opacity(0.5), accent], startPoint: .top, endPoint: .bottom),
                                            lineWidth: hot || state.expanded ? 1.8 : 1.4))
                .neon(accent, hot || state.expanded ? 1.2 : 0.75)
                .flash(.notch)
                .padding(.horizontal, -3).padding(.bottom, -3)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hot = h } }
        .help("Open Melcolm (⌃⌥Space)")
        .animation(.easeOut(duration: 0.2), value: state.expanded)
    }
}

extension View {
    /// Remembers where a bar cell is, so a drag can tell what it's over.
    func dragFrame(_ key: String) -> some View {
        background(GeometryReader { p in
            Color.clear
                .onAppear { SpaceDragModel.shared.frames[key] = p.frame(in: .global) }
                .onChange(of: p.frame(in: .global)) { _, f in SpaceDragModel.shared.frames[key] = f }
        })
    }
}

/// Holds the system light/dark state (no @State: the command-line tools cannot build SwiftUI macros).
final class SystemTheme: ObservableObject {
    static let shared = SystemTheme()
    @Published var light = Appearance.systemIsLight
}

/// Small tab row inside a Settings tab: shows one group of that tab's settings at a time.
struct SubTabs<C: View>: View {
    let items: [String]
    @AppStorage var sel: String
    let content: (String) -> C
    init(_ key: String, _ items: [String], @ViewBuilder content: @escaping (String) -> C) {
        self.items = items; self.content = content
        _sel = AppStorage(wrappedValue: items[0], "sub." + key)
    }
    var body: some View {
        let cur = items.contains(sel) ? sel : items[0]
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(items, id: \.self) { n in
                    let on = n == cur
                    Button { sel = n } label: {
                        Text(n).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(on ? .white : .white.opacity(0.55))
                            .frame(maxWidth: .infinity).frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Color(white: 0.24) : Color(white: 0.1)))
                            .contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
            }
            content(cur)
        }
    }
}
