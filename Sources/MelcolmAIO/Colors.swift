import AppKit
import SwiftUI

/// The colours of the bar itself (the closed island). Stored as hex text; empty means the default.
enum BarColor: String, CaseIterable {
    case outline = "colOutline", notch = "colNotch", statusBox = "colStatusBox", status = "colStatus"
    case displayBox = "colDisplayBox", number = "colNumber", space = "colSpace"

    var title: String {
        switch self {
        case .outline: "Island and divider outlines"
        case .notch: "Notch outline"
        case .statusBox: "Play / Open box outline"
        case .status: "Music note, wave and timer"
        case .displayBox: "Box outlines"
        case .number: "Display number"
        case .space: "Space highlight"
        }
    }
    var fallback: Color {
        switch self {
        case .outline: .white.opacity(0.28)
        case .notch, .statusBox, .status, .number: accent
        case .displayBox: .white.opacity(0.55)
        case .space: Color(red: 0.25, green: 0.88, blue: 1.0)
        }
    }
    /// The colour in use right now. Every box outline (display boxes, notch, Play / Open box) is one colour.
    var color: Color {
        if self == .notch || self == .statusBox { return BarColor.displayBox.color }
        return Color(hex: Prefs.d.string(forKey: rawValue) ?? "") ?? fallback
    }
    /// The rows on the Colours page (the notch and Play / Open box follow "Box outlines").
    static let shown: [BarColor] = [.outline, .displayBox, .status, .number, .space]
    /// True when picking `self` colours `p` too.
    func covers(_ p: BarColor) -> Bool { p == self || (self == .displayBox && (p == .notch || p == .statusBox)) }
}

extension Color {
    init?(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .white
        return String(format: "%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

struct ColorsPage: View {
    @AppStorage("colRev") var rev = 0       // views that draw the bar watch this, so a change shows at once
    static let swatches = ["FFFFFF", "66A0FF", "40E0FF", "5CE08A", "FFD84D", "FF9F40", "FF5A6A", "C77DFF", "FF7ACB"]

    var body: some View {
        let _ = rev
        VStack(alignment: .leading, spacing: 4) {
            ForEach(BarColor.shown, id: \.self) { c in
                let cur = Prefs.d.string(forKey: c.rawValue) ?? ""
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        Text(c.title).font(.system(size: 12.5, weight: .medium))
                        Spacer(minLength: 8)
                        MiniBar(part: c)
                    }
                    HStack(spacing: 7) {
                        ForEach(Self.swatches, id: \.self) { h in
                            Button { set(c, h) } label: {
                                Circle().fill(Color(hex: h) ?? .white).frame(width: 20, height: 20)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: cur.uppercased() == h ? 2 : 0))
                                    .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                            }.buttonStyle(.plain)
                        }
                        ColorPicker("", selection: Binding(get: { c.color }, set: { set(c, $0.hex) }), supportsOpacity: false).labelsHidden()
                        Spacer(minLength: 0)
                        Button("Reset") { set(c, "") }.buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(cur.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(accent)).disabled(cur.isEmpty)
                    }
                }.padding(.vertical, 6)
                Divider().opacity(0.3)
            }
            Button { BarColor.allCases.forEach { Prefs.d.removeObject(forKey: $0.rawValue) }; rev += 1 } label: {
                Text("Reset all colours").font(.system(size: 12, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 30)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.08)))
            }.buttonStyle(.plain).padding(.top, 6)
        }
    }

    func set(_ c: BarColor, _ hex: String) {
        if hex.isEmpty { Prefs.d.removeObject(forKey: c.rawValue) } else { Prefs.d.set(hex, forKey: c.rawValue) }
        rev += 1
        ColorFlash.shared.flash(c)
    }
}

/// A small drawing of the bar for the Colours page. The part this row colours is drawn in its
/// live colour (so picking a colour changes it right here); every other part is faded back.
struct MiniBar: View {
    let part: BarColor
    func col(_ p: BarColor) -> Color { p.color.opacity(part.covers(p) ? 1 : 0.22) }
    func glow(_ p: BarColor) -> CGFloat { part.covers(p) ? 1 : 0 }
    var body: some View {
        let island = UnevenRoundedRectangle(bottomLeadingRadius: 9, bottomTrailingRadius: 9, style: .continuous)
        HStack(spacing: 6) {
            // Display boxes: number + a full-screen app, the current one lit by the Space highlight.
            ForEach(1...2, id: \.self) { n in
                HStack(spacing: 3) {
                    Text("\(n)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(col(.number))
                        .neon(BarColor.number.color, glow(.number) * 0.5)
                        .frame(width: 14, height: 16)
                        .background(RoundedRectangle(cornerRadius: 4).fill(n == 1 ? col(.space).opacity(part == .space ? 0.3 : 0.1) : .clear)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(n == 1 ? col(.space) : .clear, lineWidth: 1.2))
                            .neon(BarColor.space.color, n == 1 ? glow(.space) * 0.8 : 0))
                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.35)).frame(width: 12, height: 12)
                }
                .padding(.horizontal, 4).frame(height: 20)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(col(.displayBox), lineWidth: 1.2)
                    .neon(BarColor.displayBox.color, glow(.displayBox) * 0.8))
            }
            // The notch.
            UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6, style: .continuous)
                .fill(Color.black).frame(width: 38, height: 18)
                .overlay(UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6, style: .continuous)
                    .strokeBorder(col(.notch), lineWidth: 1.2))
                .neon(BarColor.notch.color, glow(.notch) * 0.8)
            // Play / Open box with the music note and wave inside.
            HStack(spacing: 3) {
                Image(systemName: "music.note").font(.system(size: 10, weight: .bold))
                HStack(spacing: 1.5) { ForEach([5.0, 9, 6, 11, 7], id: \.self) { h in Capsule().frame(width: 2, height: h) } }
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
            .foregroundStyle(col(.status))
            .padding(.horizontal, 5).frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(col(.statusBox), lineWidth: 1.2)
                .neon(BarColor.statusBox.color, glow(.statusBox) * 0.8))
        }
        .padding(.horizontal, 8).frame(height: 28)
        .background(island.fill(Color.black))
        .overlay(island.strokeBorder(col(.outline), lineWidth: 1.4).neon(BarColor.outline.color, glow(.outline) * 0.6))
        // The outline colour also draws the lines between the main bar, page bar, page and utility bar.
        .overlay(alignment: .bottom) {
            if part == .outline {
                VStack(spacing: 5) {
                    Rectangle().fill(col(.outline)).frame(height: 1.2)
                    Rectangle().fill(col(.outline)).frame(height: 1.2)
                }.padding(.horizontal, 2).offset(y: 9).neon(BarColor.outline.color, 0.5)
            }
        }
        .padding(.bottom, part == .outline ? 12 : 0)
        .allowsHitTesting(false)
        .help("Where \(part.title.lowercased()) shows on the bar")
    }
}

/// Picking a colour makes that part of the real bar glow for a moment, so you see what changed.
final class ColorFlash: ObservableObject {
    static let shared = ColorFlash()
    @Published var part: BarColor?
    private var token = 0
    func flash(_ p: BarColor) {
        token += 1; let t = token
        withAnimation(.easeOut(duration: 0.15)) { self.part = p }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            guard let self, token == t else { return }
            withAnimation(.easeOut(duration: 0.45)) { self.part = nil }
        }
    }
}

struct FlashPart: ViewModifier {
    let part: BarColor
    @ObservedObject var f = ColorFlash.shared
    func body(content: Content) -> some View {
        let on = f.part?.covers(part) == true
        content.brightness(on ? 0.3 : 0).neon(part.color, on ? 2.6 : 0)
    }
}

extension View {
    func flash(_ p: BarColor) -> some View { modifier(FlashPart(part: p)) }
}

// MARK: - Neon look shared by every box on the bar

extension View {
    /// A clean neon glow: a tight bright edge plus a soft halo.
    func neon(_ c: Color, _ strength: CGFloat = 1) -> some View {
        self.shadow(color: c.opacity(min(1, 0.95 * strength)), radius: 1.2 * strength)
            .shadow(color: c.opacity(min(1, 0.6 * strength)), radius: 6 * strength)
    }
}

/// A box on the bar, drawn in the chosen Box style: Outlined (neon edge), Soft (faint fill, no edge)
/// or Minimal (nothing; spacing and the small dividers do the grouping). A drop/drag target still glows.
struct BarBox: View {
    let color: Color
    var strength: CGFloat = 1
    @AppStorage("boxStyle") var style = "soft"
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let hot = strength > 1   // something is being dragged onto it: always show it
        switch hot ? "outlined" : style {
        case "outlined": NeonBox(color: color, strength: strength)
        case "minimal": Color.clear
        default: r.fill(Color.white.opacity(0.07)).overlay(r.fill(color.opacity(0.05)))
        }
    }
}

/// One rounded box with a neon outline: dark glass inside, bright edge, soft glow.
struct NeonBox: View {
    let color: Color
    var radius: CGFloat = 9
    var strength: CGFloat = 1
    var body: some View {
        let r = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            r.fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
            r.fill(color.opacity(0.06))
            r.strokeBorder(LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .top, endPoint: .bottom), lineWidth: 1.3)
                .neon(color, strength)
            r.inset(by: 1.5).strokeBorder(.white.opacity(0.07), lineWidth: 0.5)
        }
    }
}

// MARK: - Hover highlight (a master rule): whatever you rest on lifts up and glows in its own colour

final class HoverModel: ObservableObject {
    static let shared = HoverModel()
    @Published var item: String?
    @Published var island = false
}

struct HoverLift: ViewModifier {
    let id: String
    let color: Color
    var radius: CGFloat = 7
    @ObservedObject var h = HoverModel.shared
    func body(content: Content) -> some View {
        let on = h.item == id
        let r = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                r.fill(color.opacity(on ? 0.16 : 0))
                    .overlay(r.strokeBorder(color.opacity(on ? 0.95 : 0), lineWidth: 1.2))
                    .neon(color, on ? 0.8 : 0)
            }
            .scaleEffect(on ? 1.07 : 1)
            .offset(y: on ? -1.5 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: on)
            .onHover { inside in
                if inside { h.item = id } else if h.item == id { h.item = nil }
            }
    }
}

extension View {
    func hoverLift(_ id: String, _ color: Color, radius: CGFloat = 7) -> some View { modifier(HoverLift(id: id, color: color, radius: radius)) }
}


/// Settings ▸ Display & Colors: what the bar and panel look like, each with a picture and an on/off tick.
struct DisplayLookPage: View {
    /// Which part to show: "box", "hint" or "names" (all in the Display & Colors tab), or "all".
    var part = "all"
    @AppStorage("colRev") var rev = 0
    @AppStorage("boxStyle") var boxStyle = "soft"
    @AppStorage("showSpaceHint") var showHint = true
    @AppStorage("labelMain") var labelMain = true
    @AppStorage("labelPageBar") var labelPageBar = true
    @AppStorage("labelUtility") var labelUtility = true

    /// A small picture of the open bar: four tinted areas, with the names showing or not as ticked.
    var bandPreview: some View {
        func chip(_ w: CGFloat, _ on: Bool = false) -> some View { Capsule().fill(.white.opacity(on ? 0.5 : 0.18)).frame(width: w, height: 9) }
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                if labelMain { BandCaption(text: "Main bar", icon: "menubar.rectangle", color: Band.mainText) }
                HStack(spacing: 5) { chip(22, true); chip(22); Spacer(); chip(40) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Band.main)
            BandLine()
            VStack(alignment: .leading, spacing: 4) {
                if labelPageBar { BandCaption(text: "Page bar", icon: "square.grid.2x2.fill", color: Band.pageBarText) }
                HStack(spacing: 5) { chip(30, true); chip(44); chip(38); chip(36) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Band.pageBar)
            BandLine()
            VStack(alignment: .leading, spacing: 4) { RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.08)).frame(height: 26) }
                .padding(10).frame(maxWidth: .infinity).background(Band.page)
            BandLine()
            VStack(alignment: .leading, spacing: 4) {
                if labelUtility { BandCaption(text: "Utility bar", icon: "slider.horizontal.3", color: Band.utilityText) }
                HStack(spacing: 5) { chip(36); chip(30); chip(34); chip(28) }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Band.utility)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .animation(.easeOut(duration: 0.18), value: labelMain).animation(.easeOut(duration: 0.18), value: labelPageBar).animation(.easeOut(duration: 0.18), value: labelUtility)
    }

    /// A small picture of the screen's top edge: menu bar with the island, then the open bar's page bar row, with or without the reminder.
    func hintPreview(_ title: String, on: Bool) -> some View {
        let current = showHint == on
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: current ? "checkmark.circle.fill" : "circle").font(.system(size: 11)).foregroundStyle(current ? accent : .secondary)
                Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(current ? Color.primary : .secondary)
            }
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "apple.logo").font(.system(size: 8))
                    Capsule().fill(.white.opacity(0.35)).frame(width: 18, height: 4)
                    Capsule().fill(.white.opacity(0.2)).frame(width: 14, height: 4)
                    Spacer()
                    UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6).fill(.black).frame(width: 54, height: 14)
                        .overlay(UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6).strokeBorder(accent.opacity(0.7), lineWidth: 1))
                    Spacer()
                    Capsule().fill(.white.opacity(0.2)).frame(width: 12, height: 4)
                    Capsule().fill(.white.opacity(0.2)).frame(width: 12, height: 4)
                }.padding(.horizontal, 8).frame(height: 16).background(Color(white: 0.22))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        BandCaption(text: "Page bar", icon: "square.grid.2x2.fill", color: Band.pageBarText).fixedSize()
                        if on {
                            HStack(spacing: 3) {
                                Text("\u{2190}").font(.system(size: 7, weight: .heavy)); Text("\u{2192}").font(.system(size: 7, weight: .heavy))
                                Text("switch Space").font(.system(size: 8)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, 5).frame(height: 14)
                            .background(RoundedRectangle(cornerRadius: 5).fill(accent.opacity(0.1)).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(accent.opacity(0.6), lineWidth: 1)))
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 4) { Capsule().fill(accent.opacity(0.5)).frame(width: 26, height: 8); Capsule().fill(.white.opacity(0.18)).frame(width: 30, height: 8) }
                }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Band.pageBar)
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(current ? accent : .white.opacity(0.14), lineWidth: current ? 1.5 : 1))
            .opacity(current ? 1 : 0.55)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeOut(duration: 0.2), value: showHint)
    }

    var body: some View {
        let _ = rev
        VStack(alignment: .leading, spacing: 4) {
            if part == "all" || part == "box" {
            VStack(alignment: .leading, spacing: 6) {
                Text("Box style").font(.system(size: 12.5, weight: .medium))
                Picker("", selection: $boxStyle) {
                    Text("Outlined").tag("outlined"); Text("Soft").tag("soft"); Text("Minimal").tag("minimal")
                }.pickerStyle(.segmented).labelsHidden()
                Text(boxStyle == "outlined" ? "A glowing outline around each box." : boxStyle == "soft" ? "A faint fill, no outline. Calm, still grouped." : "No boxes. Spacing and thin dividers keep things apart.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(.vertical, 6)
            }
            if part == "all" || part == "hint" {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Space reminder").font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Toggle("", isOn: $showHint).labelsHidden()
                }
                Text("A reminder on the page bar row, under the menu bar, that the arrow keys switch Spaces. Shows only when you open the bar yourself. The two pictures show exactly how it looks; yours is highlighted.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 10) {
                    hintPreview("On", on: true)
                    hintPreview("Off", on: false)
                }
            }.padding(.vertical, 6)
            }
            if part == "all" || part == "names" {
            VStack(alignment: .leading, spacing: 8) {
                Text("Each area of the open bar has its own tint. Tick a name on to show its caption. The picture below follows your ticks.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack { Text("Main bar name").font(.system(size: 12)); Spacer(); Toggle("", isOn: $labelMain).labelsHidden() }
                HStack { Text("Page bar name").font(.system(size: 12)); Spacer(); Toggle("", isOn: $labelPageBar).labelsHidden() }
                HStack { Text("Utility bar name").font(.system(size: 12)); Spacer(); Toggle("", isOn: $labelUtility).labelsHidden() }
                bandPreview
            }.padding(.vertical, 6)
            }
        }
    }
}
