import AppKit
import CoreLocation
import CoreWLAN
import IOBluetooth
import SwiftUI

/// Wi-Fi networks in range and paired Bluetooth devices, like the Control Center menus — split into what is
/// connected right now, what is saved (paired) but not connected, and what else is around.
final class NetworkModel: NSObject, ObservableObject, CLLocationManagerDelegate, CWEventDelegate {
    struct Net: Identifiable, Equatable {
        let ssid: String; let bars: Int; let secure: Bool; let known: Bool; let hotspot: Bool
        var inRange = true
        var id: String { ssid }
    }
    struct Device: Identifiable, Equatable {
        let address: String; let name: String; let connected: Bool; let icon: String
        var lastUsed: Date? = nil
        var id: String { address }
    }

    @Published var nets: [Net] = []
    /// Saved networks that aren't in range right now (newest saved first).
    @Published var savedAway: [Net] = []
    @Published var scanning = false
    @Published var joining: String?
    @Published var askPassword: String?      // SSID waiting for a password
    @Published var password = ""
    @Published var error: String?
    @Published var showOther = false
    @Published var showAway = false
    @Published var openWifi = false      // the lists, in the small pop-up
    @Published var openBT = false
    @Published var tab = 0              // pop-up: 0 Wi-Fi, 1 Bluetooth
    @Published var devices: [Device] = []
    @Published var busy: Set<String> = []
    @Published var btError: String?
    /// The network you're on and its signal (0–3), kept live by Wi-Fi events.
    @Published var current: String?
    @Published var currentBars = 0
    /// Called when the connection changes, so the bar and toggles update straight away.
    var onChange: () -> Void = {}

    private var raw: [String: CWNetwork] = [:]
    private let location = CLLocationManager()
    private var known: [String] = []
    private var btNote: IOBluetoothUserNotification?

    override init() {
        super.init()
        location.delegate = self
        // Live updates: joining, dropping or changing networks shows at once (no waiting for the next scan).
        let c = CWWiFiClient.shared()
        c.delegate = self
        for ev in [CWEventType.ssidDidChange, .linkDidChange, .powerDidChange] { try? c.startMonitoringEvent(with: ev) }
        // Bluetooth devices connecting or dropping show at once too.
        btNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(btConnected(_:device:)))
        readCurrent()
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { DispatchQueue.main.async { self.readCurrent(); self.onChange() } }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { DispatchQueue.main.async { self.readCurrent(); self.onChange() } }
    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { DispatchQueue.main.async { self.readCurrent(); self.onChange(); self.scan() } }

    private func readCurrent() {
        let s = iface?.ssid(), r = iface?.rssiValue() ?? -100
        if s != current { current = s }
        let b = s == nil ? 0 : Self.bars(r)
        if b != currentBars { currentBars = b }
    }
    static func bars(_ rssi: Int) -> Int { rssi > -60 ? 3 : rssi > -72 ? 2 : 1 }

    /// macOS only names Wi-Fi networks for apps allowed to use Location.
    func askLocation() {
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { scan() }

    var iface: CWInterface? { CWWiFiClient.shared().interface() }

    func scan() {
        askLocation()
        readCurrent()
        guard !scanning, let i = iface, i.powerOn() else { return }
        // The last scan macOS already did shows instantly; the fresh scan replaces it a moment later.
        if nets.isEmpty, let cached = i.cachedScanResults(), !cached.isEmpty { apply(cached, known.isEmpty ? [] : known, done: false) }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let known = Self.preferred(i.interfaceName ?? "en0")
            DispatchQueue.main.async { if self.nets.count > 0 { self.apply(Set(self.raw.values), known, done: false) } }
            let found = (try? i.scanForNetworks(withName: nil)) ?? []
            DispatchQueue.main.async { self.apply(found, known) }
        }
    }

    private func apply(_ found: Set<CWNetwork>, _ known: [String], done: Bool = true) {
        self.known = known
        var best: [String: CWNetwork] = [:]
        for n in found {
            guard let s = n.ssid, !s.isEmpty else { continue }
            if let b = best[s], b.rssiValue >= n.rssiValue { continue }
            best[s] = n
        }
        raw = best
        readCurrent()
        let current = self.current
        func hot(_ s: String) -> Bool { let low = s.lowercased(); return ["iphone", "ipad", "hotspot", "pixel", "galaxy", "android"].contains { low.contains($0) } }
        let list = best.values.map { n -> Net in
            let s = n.ssid ?? ""
            return Net(ssid: s, bars: Self.bars(n.rssiValue), secure: !n.supportsSecurity(.none), known: known.contains(s) || s == current, hotspot: hot(s))
        }
        nets = list.sorted { ($0.bars, $1.ssid) > ($1.bars, $0.ssid) }
        savedAway = known.filter { k in k != current && best[k] == nil }
            .map { Net(ssid: $0, bars: 0, secure: true, known: true, hotspot: hot($0), inRange: false) }
        if done { scanning = false }
    }

    static func preferred(_ name: String) -> [String] {
        let p = Process(); let out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        p.arguments = ["-listpreferredwirelessnetworks", name]
        p.standardOutput = out; p.standardError = Pipe()
        try? p.run(); p.waitUntilExit()
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return text.split(separator: "\n").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Known and open networks join straight away; a new locked one asks for its password first.
    func join(_ n: Net) {
        error = nil
        if n.secure && !n.known && askPassword != n.ssid { askPassword = n.ssid; password = ""; return }
        connect(n.ssid, password: n.known ? nil : (n.secure ? password : nil))
    }

    func submitPassword() { if let s = askPassword { connect(s, password: password) } }

    private func connect(_ ssid: String, password: String?) {
        guard let i = iface, joining != ssid else { return }
        joining = ssid
        let net = raw[ssid]
        let isKnown = known.contains(ssid)
        DispatchQueue.global(qos: .userInitiated).async {
            var ok = false
            if let net, password != nil || !isKnown {
                ok = (try? i.associate(to: net, password: password)) != nil
            } else {
                // Saved network: join the one already found in the scan with its saved password (fast, no re-scan);
                // if macOS wants the password handed over, networksetup takes it from the keychain.
                if let net { ok = (try? i.associate(to: net, password: nil)) != nil }
                if !ok {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
                    p.arguments = ["-setairportnetwork", i.interfaceName ?? "en0", ssid]
                    let out = Pipe(); p.standardOutput = out; p.standardError = out
                    try? p.run(); p.waitUntilExit()
                    let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    ok = p.terminationStatus == 0 && !text.lowercased().contains("error") && !text.lowercased().contains("could not")
                }
            }
            // Wait for the link to be up (usually well under a second), so "Connected" is true when it shows.
            if ok { for _ in 0..<20 where i.ssid() != ssid { Thread.sleep(forTimeInterval: 0.15) } }
            DispatchQueue.main.async {
                self.joining = nil
                if ok { self.askPassword = nil; self.password = "" }
                else { self.error = "Couldn't join \(ssid). " + (self.phones.contains { $0.name == ssid }
                    ? "Check Personal Hotspot is on and the phone is nearby and unlocked." : "Check the password, or move closer.") }
                self.readCurrent(); self.onChange()
                self.scan()
            }
        }
    }

    /// Paired iPhones / iPads: each one can share its Personal Hotspot (Instant Hotspot).
    var phones: [Device] { devices.filter { $0.icon == "iphone" || $0.icon == "ipad" } }

    /// Joins a phone's hotspot by its name. Works while the phone is close and Personal Hotspot is on.
    func joinPhone(_ d: Device) {
        error = nil
        if let n = nets.first(where: { $0.ssid == d.name }) { join(n); return }
        connect(d.name, password: nil)
    }

    func disconnect() { iface?.disassociate(); readCurrent(); onChange(); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.scan() } }

    // MARK: Bluetooth

    var connectedDevices: [Device] { devices.filter(\.connected) }
    var pairedDevices: [Device] { devices.filter { !$0.connected } }

    func refreshDevices() {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let list = paired.map { d in
            Device(address: d.addressString ?? d.name ?? "?", name: d.name ?? "Device", connected: d.isConnected(), icon: Self.icon(d), lastUsed: d.recentAccessDate())
        }
        // Connected first; then the ones you used most recently.
        let sorted = list.sorted { a, b in
            if a.connected != b.connected { return a.connected }
            let ta = a.lastUsed ?? .distantPast, tb = b.lastUsed ?? .distantPast
            return ta != tb ? ta > tb : a.name < b.name
        }
        if sorted != devices { devices = sorted }
    }

    @objc private func btConnected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(btDisconnected(_:device:)))
        DispatchQueue.main.async { self.refreshDevices(); self.onChange() }
    }
    @objc private func btDisconnected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        DispatchQueue.main.async { self.refreshDevices(); self.onChange() }
    }

    /// Connect or disconnect. Connecting tries twice (a sleepy device often answers the second call) and the row
    /// says "Connected" the moment it is, instead of after a fixed wait.
    func toggle(_ dev: Device) {
        guard let d = IOBluetoothDevice(addressString: dev.address), !busy.contains(dev.address) else { return }
        busy.insert(dev.address); btError = nil
        let wantOn = !d.isConnected()
        DispatchQueue.global(qos: .userInitiated).async {
            var done = false
            for attempt in 0..<(wantOn ? 2 : 1) where !done {
                if wantOn { _ = d.openConnection(nil, withPageTimeout: 0x2000, authenticationRequired: false) } else { d.closeConnection() }
                for _ in 0..<(wantOn ? 24 : 12) {
                    if d.isConnected() == wantOn { done = true; break }
                    Thread.sleep(forTimeInterval: 0.25)
                }
                if !done && attempt == 0 && wantOn { d.closeConnection(); Thread.sleep(forTimeInterval: 0.3) }
            }
            DispatchQueue.main.async {
                self.busy.remove(dev.address); self.refreshDevices(); self.onChange()
                if !done { self.btError = wantOn ? "Couldn't connect to \(dev.name). Make sure it's on, charged and nearby." : "Couldn't disconnect \(dev.name)." }
            }
        }
    }

    static func icon(_ d: IOBluetoothDevice) -> String {
        let n = (d.name ?? "").lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") || n.contains("headphone") || n.contains("buds") { return "headphones" }
        if n.contains("keyboard") { return "keyboard" }
        if n.contains("mouse") { return "magicmouse" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if n.contains("iphone") { return "iphone" }
        if n.contains("ipad") { return "ipad" }
        if n.contains("watch") { return "applewatch" }
        if n.contains("speaker") || n.contains("homepod") { return "hifispeaker" }
        switch d.deviceClassMajor {
        case 0x04: return "headphones"
        case 0x05: return "keyboard"
        case 0x02: return "iphone"
        default: return "dot.radiowaves.left.and.right"
        }
    }
}

// MARK: - Views

/// "Choose a network ›" in the small pop-up: opens the full list right there.
/// "Show all 14" / "Show less" under a list. No animation, so the pop-up resizes in one go.
func expand(_ open: Bool, count: Int, _ toggle: @escaping () -> Void) -> some View {
    Button(action: toggle) {
        HStack {
            Text(open ? "Show less" : "Show all \(count)").font(.system(size: 12, weight: .semibold))
            Spacer()
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 12).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.07)))
        .contentShape(Rectangle())
    }.buttonStyle(PressStyle())
}

func more(_ title: String, open: Binding<Bool>) -> some View {
    Button { withAnimation(.easeOut(duration: 0.2)) { open.wrappedValue.toggle() } } label: {
        HStack {
            Image(systemName: "list.bullet").font(.system(size: 11, weight: .semibold))
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
        }
        .foregroundStyle(.white.opacity(0.85)).padding(.horizontal, 12).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.07)))
        .contentShape(Rectangle())
    }.buttonStyle(PressStyle())
}

/// A round icon that fills with the accent colour when that thing is on or connected.
struct NetIcon: View {
    let name: String; let on: Bool; var saved = false; var dim = false
    var body: some View {
        Image(systemName: name).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(on ? .white : .white.opacity(dim ? 0.4 : 0.85))
            .frame(width: 26, height: 26)
            .background(Circle().fill(on ? AnyShapeStyle(accent) : AnyShapeStyle(.white.opacity(dim ? 0.06 : 0.12))))
            .overlay(Circle().strokeBorder(saved && !on ? accent.opacity(dim ? 0.35 : 0.8) : .clear, lineWidth: 1.5))
            // Connected right now: a small green dot, so "active" vs "saved" reads at a glance.
            .overlay(alignment: .bottomTrailing) {
                if on { Circle().fill(Color.green).frame(width: 8, height: 8).overlay(Circle().strokeBorder(Color.black, lineWidth: 1.5)).offset(x: 2, y: 2) }
            }
    }
}

struct NetRow<Trailing: View>: View {
    let icon: String; let on: Bool; let title: String; var subtitle: String? = nil
    var saved = false; var dim = false
    let action: () -> Void
    @ViewBuilder var trailing: Trailing
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                NetIcon(name: icon, on: on, saved: saved, dim: dim)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: on ? .semibold : .regular)).lineLimit(1).opacity(dim ? 0.55 : 1)
                    if let subtitle { Text(subtitle).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                trailing
            }
            .padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Wi-Fi and Bluetooth. In the small pop-up only one shows at a time (tabs on top), so it always fits the screen.
struct NetworkPage: View {
    @EnvironmentObject var net: NetworkModel
    @Environment(\.lightPage) var light
    var body: some View {
        if light {
            CompactStack {
                Picker("", selection: $net.tab) { Text("Wi-Fi").tag(0); Text("Bluetooth").tag(1) }
                    .pickerStyle(.segmented).labelsHidden()
                if net.tab == 0 { WifiPage() } else { BluetoothPage() }
            }
        } else { CompactStack { WifiPage(); BluetoothPage() } }
    }
}

/// "Connected · Strong signal", "2 connected · 5 paired": what's active against everything you have, in one line.
func netSummary(_ parts: [String]) -> some View {
    Text(parts.filter { !$0.isEmpty }.joined(separator: "  ·  ")).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 2)
}

func signalWord(_ bars: Int) -> String { bars >= 3 ? "Strong signal" : bars == 2 ? "Good signal" : "Weak signal" }

let lastUsedFormat: RelativeDateTimeFormatter = { let f = RelativeDateTimeFormatter(); f.unitsStyle = .full; return f }()

struct WifiPage: View {
    @EnvironmentObject var system: SystemModel
    @EnvironmentObject var net: NetworkModel
    @Environment(\.lightPage) var light

    var body: some View {
        CompactStack {
            let current = net.current ?? system.wifiName
            ToggleRow(icon: system.wifiOn ? "wifi" : "wifi.slash", title: "Wi-Fi",
                      subtitle: system.wifiOn ? (current.map { "Connected to \($0)" } ?? "On · not connected") : "Off", on: system.wifiOn,
                      action: { system.toggleWifi(); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { net.scan() } })
            if system.wifiOn {
                // Three groups: the one you're on, saved ones in range (one click joins), then everything else nearby.
                let others = net.nets.filter { $0.ssid != current && !$0.hotspot }
                let saved = others.filter(\.known).sorted { ($0.bars, $1.ssid) > ($1.bars, $0.ssid) }
                let fresh = others.filter { !$0.known }
                netSummary([current == nil ? "Not connected" : "1 connected", "\(saved.count) saved nearby",
                            "\(fresh.count) other\(fresh.count == 1 ? "" : "s") in range", "\(saved.count + net.savedAway.count + (current == nil ? 0 : 1)) saved in all"])
                sectionLabel("CONNECTED")
                if let current {
                    Card {
                        NetRow(icon: "wifi", on: true, title: current, subtitle: "Connected · \(signalWord(net.currentBars))", saved: true, action: {}) {
                            Button("Disconnect") { net.disconnect() }.buttonStyle(.plain)
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text(net.joining.map { "Connecting to \($0)…" } ?? "Not connected to any network. Pick a saved one below.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                hotspotSection(current: current)
                if light {
                    // Pop-up: the lists scroll in a fixed box, so the pop-up never changes size.
                    ScrollView(showsIndicators: true) {
                        VStack(spacing: 6) { lists(saved: saved, fresh: fresh, limit: false) }
                    }.frame(height: min(CGFloat(saved.count + fresh.count + net.savedAway.count) * 44 + 90, 260))
                } else { lists(saved: saved, fresh: fresh, limit: true) }
                if let e = net.error { Text(e).font(.system(size: 11)).foregroundStyle(.orange) }
            }
            SettingsLink(title: "Wi-Fi Settings", pane: "com.apple.wifi-settings-extension")
        }
        .onAppear { net.scan(); net.refreshDevices() }
    }

    @ViewBuilder func lists(saved: [NetworkModel.Net], fresh: [NetworkModel.Net], limit: Bool) -> some View {
        HStack {
            sectionLabel("SAVED · IN RANGE")
            Spacer()
            if net.scanning { ProgressView().controlSize(.mini) }
        }
        if saved.isEmpty {
            Text(net.scanning ? "Looking for networks…" : "None of your saved networks are nearby.")
                .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        } else { netList(saved, kind: .saved) }
        if !fresh.isEmpty {
            sectionLabel("OTHER NETWORKS")
            netList(limit && !net.showOther ? Array(fresh.prefix(5)) : fresh, kind: .fresh)
            if limit && fresh.count > 5 { expand(net.showOther, count: fresh.count) { net.showOther.toggle() } }
        } else if !net.scanning && saved.isEmpty {
            Text("No networks found. If none ever show, allow Location for Melcolm in Privacy settings.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        if !net.savedAway.isEmpty {
            sectionLabel("SAVED · NOT IN RANGE")
            netList(net.showAway ? net.savedAway : Array(net.savedAway.prefix(limit ? 3 : 4)), kind: .away)
            if net.savedAway.count > (limit ? 3 : 4) { expand(net.showAway, count: net.savedAway.count) { net.showAway.toggle() } }
        }
    }

    /// Personal Hotspot: phones that can share their connection, plus any hotspot networks in range.
    @ViewBuilder func hotspotSection(current: String?) -> some View {
        let spots = net.nets.filter { $0.hotspot && $0.ssid != current }
        let phones = net.phones.filter { p in p.name != current && !spots.contains { $0.ssid == p.name } }
        VStack(spacing: 6) {
            HStack { sectionLabel("PERSONAL HOTSPOT"); Spacer() }
            if spots.isEmpty && phones.isEmpty {
                Text("No hotspot found. Turn on Personal Hotspot on your phone and keep it close.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(spots) { n in
                            if n.id != spots.first?.id { Hairline() }
                            NetRow(icon: "personalhotspot", on: false, title: n.ssid, subtitle: n.known ? "Saved · in range" : "In range", saved: n.known, action: { net.join(n) }) {
                                HStack(spacing: 6) {
                                    if net.joining == n.ssid { Text("Connecting…").font(.system(size: 11)).foregroundStyle(.secondary); ProgressView().controlSize(.mini) }
                                    if n.secure { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                                    Image(systemName: "wifi").font(.system(size: 11)).foregroundStyle(.white.opacity(n.bars >= 2 ? 0.8 : 0.4))
                                }
                            }
                            if net.askPassword == n.ssid {
                                HStack(spacing: 8) {
                                    SecureField("Password", text: $net.password).textFieldStyle(.roundedBorder).onSubmit { net.submitPassword() }
                                    Pill("Join", filled: true) { net.submitPassword() }
                                }.padding(.bottom, 6)
                            }
                        }
                        ForEach(phones) { p in
                            if !spots.isEmpty || p.id != phones.first?.id { Hairline() }
                            NetRow(icon: "personalhotspot", on: false, title: p.name, subtitle: "Personal Hotspot · paired phone", action: { net.joinPhone(p) }) {
                                if net.joining == p.name { ProgressView().controlSize(.mini) }
                                else { Text("Connect").font(.system(size: 11, weight: .semibold)).foregroundStyle(AnyShapeStyle(accent)) }
                            }
                        }
                    }
                }
            }
        }
    }

    enum Kind { case saved, fresh, away }

    func netList(_ list: [NetworkModel.Net], kind: Kind) -> some View {
        Card {
            VStack(spacing: 0) {
                ForEach(list) { n in
                    if n.id != list.first?.id { Hairline() }
                    let sub = kind == .saved ? "Saved · not connected · \(signalWord(n.bars).lowercased())" : kind == .away ? "Saved · not nearby" : nil
                    NetRow(icon: n.hotspot ? "personalhotspot" : "wifi", on: false, title: n.ssid, subtitle: net.joining == n.ssid ? "Connecting…" : sub,
                           saved: kind != .fresh, dim: kind == .away, action: { if kind != .away { net.join(n) } }) {
                        HStack(spacing: 6) {
                            if net.joining == n.ssid { ProgressView().controlSize(.mini) }
                            if kind == .saved && net.joining != n.ssid {
                                Text("Join").font(.system(size: 11, weight: .semibold)).foregroundStyle(AnyShapeStyle(accent))
                            }
                            if kind != .away {
                                if n.secure { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                                Image(systemName: n.bars >= 3 ? "wifi" : n.bars == 2 ? "wifi.exclamationmark" : "wifi")
                                    .font(.system(size: 11)).foregroundStyle(.white.opacity(n.bars >= 2 ? 0.8 : 0.4))
                            }
                        }
                    }
                    if net.askPassword == n.ssid {
                        HStack(spacing: 8) {
                            SecureField("Password", text: $net.password).textFieldStyle(.roundedBorder)
                                .onSubmit { net.submitPassword() }
                            Pill("Join", filled: true) { net.submitPassword() }
                        }.padding(.bottom, 6)
                    }
                }
            }
        }
    }
}

struct BluetoothPage: View {
    @EnvironmentObject var system: SystemModel
    @EnvironmentObject var net: NetworkModel
    @Environment(\.lightPage) var light

    var body: some View {
        CompactStack {
            let on = net.connectedDevices, off = net.pairedDevices
            ToggleRow(icon: "dot.radiowaves.left.and.right", title: "Bluetooth",
                      subtitle: system.bluetoothOn ? (on.isEmpty ? "On · nothing connected" : "On · \(on.count) connected") : "Off", on: system.bluetoothOn,
                      action: { system.toggleBluetooth(); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { net.refreshDevices() } })
            if system.bluetoothOn && !net.devices.isEmpty {
                netSummary(["\(on.count) connected", "\(off.count) paired, not connected", "\(net.devices.count) in all"])
                if light {
                    ScrollView(showsIndicators: true) { VStack(spacing: 6) { groups(on, off, limit: false) } }
                        .frame(height: min(CGFloat(net.devices.count) * 44 + 70, 260))
                } else { groups(on, off, limit: true) }
                if let e = net.btError { Text(e).font(.system(size: 11)).foregroundStyle(.orange) }
            }
            SettingsLink(title: "Bluetooth Settings", pane: "com.apple.BluetoothSettings")
        }
        .onAppear { net.refreshDevices() }
    }

    @ViewBuilder func groups(_ on: [NetworkModel.Device], _ off: [NetworkModel.Device], limit: Bool) -> some View {
        sectionLabel("CONNECTED")
        if on.isEmpty {
            Text("Nothing connected right now.").font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        } else { deviceList(on) }
        if !off.isEmpty {
            sectionLabel("PAIRED · NOT CONNECTED")
            let shown = limit && !net.openBT ? Array(off.prefix(5)) : off
            deviceList(shown)
            if limit && off.count > 5 { expand(net.openBT, count: off.count) { net.openBT.toggle() } }
        }
    }

    func deviceList(_ list: [NetworkModel.Device]) -> some View {
        Card {
            VStack(spacing: 0) {
                ForEach(list) { d in
                    if d.id != list.first?.id { Hairline() }
                    let working = net.busy.contains(d.address)
                    let last = d.lastUsed.map { "last used " + lastUsedFormat.localizedString(for: $0, relativeTo: Date()) }
                    NetRow(icon: d.icon, on: d.connected, title: d.name,
                           subtitle: working ? (d.connected ? "Disconnecting…" : "Connecting…") : d.connected ? "Connected" : (last.map { "Paired · \($0)" } ?? "Paired · not connected"),
                           saved: true, action: { net.toggle(d) }) {
                        if working { ProgressView().controlSize(.mini) }
                        else {
                            Text(d.connected ? "Disconnect" : "Connect").font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(d.connected ? AnyShapeStyle(.secondary) : AnyShapeStyle(accent))
                        }
                    }
                }
            }
        }
    }
}
