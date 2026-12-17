import AppKit
import CoreAudio
import CoreWLAN
import IOBluetooth
import IOKit.ps
import IOKit.pwr_mgt

// MARK: - Sound

/// 'vmvc' — lives in AudioToolbox, defined here to avoid linking it.
private let kAudioHardwareServiceDeviceProperty_VirtualMainVolume: AudioObjectPropertySelector = 0x766D7663

struct OutputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
}

final class SoundModel: ObservableObject {
    @Published var volume: Double = 0.5
    @Published var muted = false
    @Published var devices: [OutputDevice] = []
    @Published var currentDevice: AudioDeviceID = 0
    @Published var inputVolume: Double = 0.5
    @Published var inputMuted = false
    @Published var inputs: [OutputDevice] = []
    @Published var currentInput: AudioDeviceID = 0
    @Published var inputAdjustable = true

    var onDeviceChange: ((String) -> Void)?

    /// Volume, mute and the device lists follow changes made anywhere else (keyboard keys, Control Center, plugging in AirPods).
    func refreshLive() {
        let out = Self.defaultDevice(input: false), inp = Self.defaultDevice(input: true)
        if out != currentDevice || inp != currentInput || Self.devices(Self.out).count != devices.count || Self.devices(Self.inp).count != inputs.count { refresh(); return }
        if let v = Self.getVolume(out, Self.out), abs(Double(v) - volume) > 0.005 { volume = Double(v) }
        let m = Self.getMute(out, Self.out); if m != muted { muted = m }
        if let v = Self.getVolume(inp, Self.inp), abs(Double(v) - inputVolume) > 0.005 { inputVolume = Double(v) }
        let im = Self.getMute(inp, Self.inp); if im != inputMuted { inputMuted = im }
    }

    init() {
        refresh()
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.refreshLive() }
        var a = Self.addr(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in
            guard let self else { return }
            refresh()
            if let n = devices.first(where: { $0.id == self.currentDevice })?.name { onDeviceChange?(n) }
        }
    }

    /// Small step up/down from the real current volume (used by scrolling on the island).
    func nudge(_ d: Double) {
        currentDevice = Self.defaultDevice(input: false)
        let now = Self.getVolume(currentDevice, Self.out).map(Double.init) ?? volume
        setVolume(min(1, max(0, now + d)))
    }

    var outputName: String { devices.first { $0.id == currentDevice }?.name ?? "Output" }

    private static let out = kAudioDevicePropertyScopeOutput
    private static let inp = kAudioDevicePropertyScopeInput

    /// True while any app (dictation, a call…) is recording from the default microphone.
    @Published var micInUse = false
    func refreshMic() {
        let dev = Self.defaultDevice(input: true)
        var running: UInt32 = 0; var size = UInt32(MemoryLayout<UInt32>.size)
        var a = Self.addr(kAudioDevicePropertyDeviceIsRunningSomewhere)
        let on = dev != 0 && AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &running) == noErr && running != 0
        if on != micInUse { micInUse = on }
    }

    func refresh() {
        devices = Self.devices(Self.out)
        currentDevice = Self.defaultDevice(input: false)
        if let v = Self.getVolume(currentDevice, Self.out) { volume = Double(v) }
        muted = Self.getMute(currentDevice, Self.out)
        inputs = Self.devices(Self.inp)
        currentInput = Self.defaultDevice(input: true)
        let iv = Self.getVolume(currentInput, Self.inp)
        inputAdjustable = iv != nil
        if let iv { inputVolume = Double(iv) }
        inputMuted = Self.getMute(currentInput, Self.inp)
    }

    func setVolume(_ v: Double) {
        volume = v
        Self.setVolume(currentDevice, Self.out, v)
        if muted && v > 0 { toggleMute() }
    }

    func setInputVolume(_ v: Double) {
        inputVolume = v
        Self.setVolume(currentInput, Self.inp, v)
    }

    func toggleMute() {
        Self.setMute(currentDevice, Self.out, !muted)
        muted = Self.getMute(currentDevice, Self.out)
    }

    func toggleInputMute() {
        Self.setMute(currentInput, Self.inp, !inputMuted)
        inputMuted = Self.getMute(currentInput, Self.inp)
    }

    func select(_ d: OutputDevice) { Self.setDefault(d.id, input: false); refresh() }
    func selectInput(_ d: OutputDevice) { Self.setDefault(d.id, input: true); refresh() }

    private static func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultDevice(input: Bool) -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = addr(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    private static func setDefault(_ dev: AudioDeviceID, input: Bool) {
        var id = dev
        var a = addr(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
    }

    private static func getVolume(_ dev: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Float32? {
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope)
        if AudioObjectHasProperty(dev, &a), AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &v) == noErr { return v }
        // Many mics only expose a per-channel volume.
        for el: UInt32 in [0, 1] {
            var c = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: scope, mElement: el)
            if AudioObjectHasProperty(dev, &c), AudioObjectGetPropertyData(dev, &c, 0, nil, &size, &v) == noErr { return v }
        }
        return nil
    }

    private static func setVolume(_ dev: AudioDeviceID, _ scope: AudioObjectPropertyScope, _ v: Double) {
        var value = Float32(v)
        let size = UInt32(MemoryLayout<Float32>.size)
        var a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope)
        if AudioObjectHasProperty(dev, &a), AudioObjectSetPropertyData(dev, &a, 0, nil, size, &value) == noErr { return }
        for el: UInt32 in [0, 1, 2] {
            var c = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: scope, mElement: el)
            if AudioObjectHasProperty(dev, &c) { AudioObjectSetPropertyData(dev, &c, 0, nil, size, &value) }
        }
    }

    private static func getMute(_ dev: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Bool {
        var v = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = addr(kAudioDevicePropertyMute, scope)
        AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &v)
        return v != 0
    }

    private static func setMute(_ dev: AudioDeviceID, _ scope: AudioObjectPropertyScope, _ on: Bool) {
        var value: UInt32 = on ? 1 : 0
        var a = addr(kAudioDevicePropertyMute, scope)
        AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private static func devices(_ scope: AudioObjectPropertyScope) -> [OutputDevice] {
        var a = addr(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size)
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids)
        return ids.compactMap { id in
            var sAddr = addr(kAudioDevicePropertyStreams, scope)
            var sSize: UInt32 = 0
            AudioObjectGetPropertyDataSize(id, &sAddr, 0, nil, &sSize)
            guard sSize > 0 else { return nil }
            var nAddr = addr(kAudioObjectPropertyName)
            var name: Unmanaged<CFString>?
            var nSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            AudioObjectGetPropertyData(id, &nAddr, 0, nil, &nSize, &name)
            let n = (name?.takeRetainedValue() as String?) ?? "Device \(id)"
            // Hide the hidden aggregate devices apps create (e.g. Zoom, Teams).
            if n.hasPrefix("CADefaultDeviceAggregate") { return nil }
            return OutputDevice(id: id, name: n)
        }
    }
}

// MARK: - Now playing

final class NowPlayingModel: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var app = ""
    @Published var playing = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    var onTrackChange: ((String, String) -> Void)?
    private var artURL = ""
    private var lastTick = Date()
    private static let logTicks = UserDefaults.standard.bool(forKey: "debugTicks")

    /// MASTER RULE: the play bar only ever glides forward. The page's own time is read in whole seconds and a
    /// little late, so a fresh read within 2.5 s of where the bar already is gets ignored (that was the
    /// "one second back, one second forward" stutter). A real jump (you seeked, a new song) still lands at once.
    static func smooth(_ old: Double, _ new: Double, playing: Bool) -> Double {
        guard playing, old > 0 else { return new }
        return abs(new - old) < 2.5 ? old : new
    }
    /// Keeps each card's bar where it was when the new read is only a little off (same tab, same song).
    private func keepSmooth(_ l: inout [BrowserMedia.Result], from old: [BrowserMedia.Result]) {
        for i in l.indices {
            guard let o = old.first(where: { $0.id == l[i].id }), o.title == l[i].title, o.duration > 0, l[i].duration > 0 else { continue }
            l[i].position = Self.smooth(o.position, l[i].position, playing: isPlaying(l[i]))
        }
    }

    init() {
        SystemNowPlaying.shared.onArtwork = { [weak self] key, img in self?.thumbs[key] = img }
        SystemNowPlaying.shared.onChange = { [weak self] in self?.refresh() }
        SystemNowPlaying.shared.start()
        // Move the progress bar smoothly between the 3-second refreshes, by the real time that passed
        // (a late timer used to add a flat second, so the bar drifted and then jumped back).
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = Date(), dt = min(2, now.timeIntervalSince(lastTick)); lastTick = now
            if playing, duration > 0 { position = min(duration, position + dt) }
            for i in others.indices where isPlaying(others[i]) && others[i].duration > 0 {
                others[i].position = min(others[i].duration, others[i].position + dt)
            }
            if Self.logTicks { BrowserMedia.log("tick main=\(String(format: "%.1f", position)) cards=\(others.map { String(format: "%.1f", $0.position) })") }
        }
    }

    var appIcon: NSImage? {
        guard app == "Spotify" || app == "Music", let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app == "Spotify" ? "com.spotify.client" : "com.apple.Music") else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    @Published var seekBlocked = false     // Chrome refused the jump (JavaScript from Apple Events is off in that profile)
    @Published var jsHint = false          // true when Chrome/Safari refused to share the artist
    private var busy = false
    private var lastBrowserTitle = ""
    private let browserQueue = DispatchQueue(label: "melcolm.browser-media")

    /// What's playing: Spotify / Music first (they report everything), then any browser tab or
    /// web app (Chrome, Safari, Brave, Edge, Arc) such as YouTube Music.
    func refresh() {
        if refreshScripts() {
            // Spotify / Music are the main row here; every other player (browser tab or desktop app) gets a card.
            let mainBundle = app == "Spotify" ? "com.spotify.client" : app == "Music" ? "com.apple.Music" : ""
            var l = BrowserMedia.scan() + NativeMedia.scan(excluding: [mainBundle])
            for i in l.indices { fillFromVideo(&l[i]); applyAX(&l[i]) }
            applySystem(&l, excluding: mainBundle)
            enforceSound(&l)
            keepSmooth(&l, from: others)
            probeAX(l)
            l = NativeMedia.keep(l) { self.isPlaying($0) }
            others = l.sorted { $0.id < $1.id }; return
        }
        // AppleScript has to run on the main thread; the scan is a few milliseconds.
        var list = BrowserMedia.scan() + NativeMedia.scan(excluding: [])
        for i in list.indices { fillFromVideo(&list[i]); applyAX(&list[i]) }
        applySystem(&list, excluding: "")
        probeAX(list)
        for i in list.indices where !list[i].knownState || held(list[i].id) { if let f = forced[list[i].id] { list[i].playing = f } }
        enforceSound(&list)
        list = NativeMedia.keep(list) { self.isPlaying($0) }
        keepSmooth(&list, from: others)
        let main = list.first(where: { forced[$0.id] ?? $0.playing }) ?? list.first
        mainID = main?.id ?? ""
        others = list.sorted { $0.id < $1.id }            // fixed order, so cards never swap places
        jsHint = list.contains { $0.needsJS }
        if main == nil, soundOnly() { return }
        applyBrowser(main)
        jsHint = list.contains { $0.needsJS }
    }

    /// What macOS says is playing (title, show, picture, time, state) goes onto that app's card. An app without a
    /// card yet (News, Instagram in a browser, any player we don't know) gets one, so everything playing shows up.
    private func applySystem(_ l: inout [BrowserMedia.Result], excluding: String) {
        guard let s = SystemNowPlaying.shared.track, s.bundle != excluding else { return }
        func fill(_ r: inout BrowserMedia.Result) {
            if !s.title.isEmpty { r.title = s.title }
            r.artist = s.artist.isEmpty ? s.album : s.artist
            r.playing = s.playing; r.knownState = true; r.needsJS = false
            if s.duration > 0 { r.duration = s.duration; r.position = s.position }
            if thumbs[s.artKey] != nil { r.artwork = s.artKey }
            r.generic = false
        }
        if let i = l.firstIndex(where: { $0.isNative && $0.bundle == s.bundle }) { fill(&l[i]); return }
        // A browser that already has tab cards is read per tab; only add a card when that browser has none.
        if BrowserMedia.isBrowser(s.bundle), l.contains(where: { !$0.isNative && BrowserMedia.bundle(of: $0) == s.bundle }) { return }
        guard let a = NSRunningApplication.runningApplications(withBundleIdentifier: s.bundle).first else { return }
        var r = BrowserMedia.Result(title: s.title, artist: "", playing: s.playing, position: 0, duration: 0, artwork: "", needsJS: false)
        r.browser = a.localizedName ?? "App"; r.url = "native:\(s.bundle)"; r.pwa = a.processIdentifier; r.bundle = s.bundle
        WebAX.nativePids.insert(a.processIdentifier)
        fill(&r)
        l.append(r)
    }

    /// Something is making sound but it isn't a tab or player we know (another site, a video app, a game):
    /// still show it, named after the app, with Play/Pause on the keyboard media key.
    private func soundOnly() -> Bool {
        guard let pid = BrowserMedia.anyAudioProcess(), let a = NSRunningApplication(processIdentifier: pid) else {
            if app.hasPrefix("sound:") { title = ""; artist = ""; app = ""; playing = false; artwork = nil; duration = 0 }
            return false
        }
        let name = a.localizedName ?? "An app"
        if app != "sound:\(name)" { title = name; artist = "Playing sound"; app = "sound:\(name)"; duration = 0; position = 0; artwork = a.icon; artURL = "" }
        playing = true
        return true
    }

    /// The play bar and buttons read from the page's accessibility tree (works with Chrome's
    /// JavaScript setting off, and without bringing the tab forward).
    private var ax: [String: (found: WebAX.Found, at: Date)] = [:]
    private var probing = false
    private func applyAX(_ r: inout BrowserMedia.Result) {
        if held(r.id) { r.playing = forced[r.id] ?? r.playing; return }
        guard !r.knownState, let (f, at) = ax[r.id], Date().timeIntervalSince(at) < 10 else { return }
        if let p = f.playing { r.playing = p; r.knownState = true; forced[r.id] = nil }
        if f.hasTime {
            r.duration = f.dur
            r.position = min(f.dur, f.pos + (r.playing ? Date().timeIntervalSince(at) : 0))
            r.needsJS = false
        }
    }
    private func probeAX(_ list: [BrowserMedia.Result]) {
        guard !probing, !list.isEmpty, AXIsProcessTrusted() else { return }
        probing = true
        let jobs = list.compactMap { r -> (String, pid_t, String, Bool)? in
            // Keep reading every player, so its state stays right when a song changes or you use the keyboard.
            guard r.browser != "Safari" || r.pwa != 0, let pid = BrowserMedia.pid(r) else { return nil }
            return (r.id, pid, r.pwa != 0 ? "" : r.title, list.filter { BrowserMedia.pid($0) == pid }.count <= 1)
        }
        browserQueue.async { [weak self] in
            var out: [String: WebAX.Found] = [:]
            for (id, pid, title, solo) in jobs { if let f = WebAX.find(pid: pid, title: title, anyPlayer: solo) { out[id] = f } }
            // Two rows that landed on the same play button can't both be right: drop both rather than mix them up.
            let ids = Array(out.keys)
            for a in ids { for b in ids where a < b {
                if let x = out[a]?.play, let y = out[b]?.play, CFEqual(x, y) { out[a] = nil; out[b] = nil }
            } }
            DispatchQueue.main.async {
                guard let self else { return }
                self.probing = false
                let now = Date()
                for (id, f) in out {
                    self.ax[id] = (f, now)
                    // Same spot as last time? Keep the time it was first seen there (to spot a frozen read).
                    if let old = self.axSince[id], abs(old.pos - f.pos) < 0.5 { } else { self.axSince[id] = (f.pos, now) }
                }
                var l = self.others
                for i in l.indices { self.applyAX(&l[i]) }
                self.enforceSound(&l)
                self.keepSmooth(&l, from: self.others)
                self.others = l
                if let m = self.mainResult, self.app == "Browser", out[m.id] != nil {
                    if !self.held(m.id) { self.playing = m.playing }
                    if m.duration > 0 { self.position = Self.smooth(self.position, m.position, playing: self.playing); self.duration = m.duration }
                }
                // Not there yet: look again soon, but only a few times per song. (This used to repeat every 0.5 s
                // forever when a player never reports its length, e.g. a paused YouTube Music tab.)
                if let m = self.mainResult, self.app == "Browser", self.duration == 0 {
                    if self.axRetryID != m.id { self.axRetryID = m.id; self.axRetries = 0 }
                    if self.axRetries < 4 {
                        self.axRetries += 1
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.refresh() }
                    }
                } else { self.axRetries = 0 }
                BrowserMedia.log("ax \(out.map { "\($0.key) pos=\($0.value.pos)/\($0.value.dur) play=\(String(describing: $0.value.playing))" })")
            }
        }
    }

    /// Where each player's read last stood, and since when. A read that stays put while sound is
    /// coming out is frozen (Chrome stops updating pages on another Space or display).
    private var axSince: [String: (pos: Double, since: Date)] = [:]
    private var axRetries = 0
    private var axRetryID = ""

    /// MASTER RULE: what you hear decides. If the browser is making sound, a player shows as playing
    /// (on its card and on the bar) even when the page's own read is stale; if it has been silent
    /// for a few seconds, nothing shows as playing. A press you just made still wins for 3 s.
    func enforceSound(_ l: inout [BrowserMedia.Result]) {
        let audible = BrowserMedia.audibleNow()
        if !audible {
            for i in l.indices where l[i].playing && !l[i].isNative && !held(l[i].id) { l[i].playing = false }
            return
        }
        // A pause you just pressed stays paused, even while the browser still reports sound.
        for i in l.indices where !l[i].isNative && forced[l[i].id] == false && Date().timeIntervalSince(pressedAt[l[i].id] ?? .distantPast) < 10 && !l[i].knownState {
            l[i].playing = false
        }
        guard !l.isEmpty, !l.contains(where: { $0.playing }) else { return }
        // The one making the sound: a song page (YouTube Music shows the song in its title only while
        // it plays), else the main card, else the first browser tab.
        guard let first = l.firstIndex(where: { !$0.isNative }) else { return }
        let pick = l.firstIndex { !$0.isNative && !$0.generic && !$0.videoID.isEmpty } ?? l.firstIndex { !$0.isNative && $0.id == mainID } ?? first
        let id = l[pick].id
        // You paused it: the browser keeps its "playing audio" flag for a few seconds after the sound stops,
        // which used to flip the button back to Pause. A pause you pressed wins for 10 s unless the page says otherwise.
        if forced[id] == false, Date().timeIntervalSince(pressedAt[id] ?? .distantPast) < 10 { return }
        l[pick].playing = true
        if let s = axSince[id], l[pick].duration > 0 {
            l[pick].position = min(l[pick].duration, s.pos + Date().timeIntervalSince(s.since))
        }
        BrowserMedia.log("sound rule: \(l[pick].title) shown as playing")
    }

    /// Every other playing or paused tab / web app, shown under the main card.
    @Published var others: [BrowserMedia.Result] = []
    @Published var thumbs: [String: NSImage] = [:]
    private var videoInfo: [String: (String, String)] = [:]

    /// Title, channel and thumbnail from the YouTube video id (no browser setting needed).
    private func fillFromVideo(_ r: inout BrowserMedia.Result) {
        let id = r.videoID
        guard !id.isEmpty else { return }
        if let (t, a) = videoInfo[id] {
            if r.title.isEmpty { r.title = t }
            if BrowserMedia.isSite(r.artist) { r.artist = a }
        } else if !fetching.contains(id) {
            fetching.insert(id)
            guard let u = URL(string: "https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=\(id)") else { return }
            URLSession.shared.dataTask(with: u) { [weak self] d, _, _ in
                let o = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                let t = o?["title"] as? String ?? ""
                let a = (o?["author_name"] as? String ?? "").replacingOccurrences(of: " - Topic", with: "")
                DispatchQueue.main.async { self?.videoInfo[id] = (t, a); self?.refresh() }
            }.resume()
        }
        if r.title.isEmpty { r.title = r.artist.isEmpty ? "YouTube" : r.artist }
        if thumbs[r.artwork] == nil, !r.artwork.isEmpty, !fetching.contains(r.artwork), let u = URL(string: r.artwork) {
            let key = r.artwork; fetching.insert(key)
            URLSession.shared.dataTask(with: u) { [weak self] d, _, _ in
                guard let d, let img = NSImage(data: d) else { return }
                DispatchQueue.main.async { self?.thumbs[key] = img }
            }.resume()
        }
    }
    private var fetching = Set<String>()

    /// Remembered play state per tab when the browser won't tell us (no JavaScript access).
    private var forced: [String: Bool] = [:]
    private var mainID = ""
    var mainResult: BrowserMedia.Result? { others.first { $0.id == mainID } ?? others.first }
    func isPlaying(_ r: BrowserMedia.Result) -> Bool { r.knownState && !held(r.id) ? r.playing : (forced[r.id] ?? r.playing) }
    /// For 3 seconds after you press Play/Pause, what you pressed wins over the page (which updates late).
    private var pressedAt: [String: Date] = [:]
    func held(_ id: String) -> Bool { Date().timeIntervalSince(pressedAt[id] ?? .distantPast) < 3 }

    /// True when no other listed player lives in the same app process as `r`.
    func soloInProcess(_ r: BrowserMedia.Result) -> Bool {
        let p = BrowserMedia.pid(r); return others.filter { BrowserMedia.pid($0) == p }.count <= 1
    }

    /// Plays or pauses exactly that tab. Others keep doing what they were doing.
    /// The button flips the instant you press it; the slow part (talking to the browser) runs in the background.
    func toggle(_ r: BrowserMedia.Result) {
        axRetries = 0          // you pressed something: allow a fresh round of quick re-reads
        let guess = !isPlaying(r)                 // what the button will show, right now
        pressedAt[r.id] = Date()
        setShown(r.id, playing: guess)
        let stamp = pressedAt[r.id]
        let saved = ax[r.id]?.found.play
        let solo = soloInProcess(r), count = others.count
        if let f = ax[r.id] { ax[r.id] = (f.found, .distantPast) }   // keep the button, drop its old play state
        browserQueue.async { [weak self] in
            guard let self else { return }
            var button = saved
            // A saved button can go stale (new song, page redrawn): if it no longer answers, find it again now.
            if button.flatMap(WebAX.label) == nil, let pid = BrowserMedia.pid(r),
               let f = WebAX.find(pid: pid, title: r.pwa != 0 ? "" : r.title, anyPlayer: solo) {
                DispatchQueue.main.async { self.ax[r.id] = (f, .distantPast) }; button = f.play
            }
            // The page's own button says the truth: "pause" showing means it is playing right now.
            let before = button.flatMap(WebAX.label)
            let was = before.map { $0.hasPrefix("pause") } ?? !guess
            var viaAX = WebAX.press(button)
            // The page sometimes answers "failed" even though the press worked: believe the button instead.
            if !viaAX, let btn = button, let before {
                Thread.sleep(forTimeInterval: 0.1)
                if let after = WebAX.label(btn), after != before { viaAX = true }
            }
            let viaJS = !viaAX && !r.isNative && BrowserMedia.togglePlay(r)
            var viaScript = !viaAX && r.isNative && NativeMedia.command(r, "playpause")
            // The app has no buttons or scripting we can reach (Podcasts): ask macOS itself, if it is that app's track.
            if !viaAX && !viaJS && !viaScript, r.isNative, SystemNowPlaying.shared.track?.bundle == r.bundle, SystemNowPlaying.shared.available {
                SystemNowPlaying.shared.send(2); viaScript = true
            }
            // The keyboard play key goes to whatever macOS thinks is playing: only safe with one player.
            if !viaAX && !viaJS && !viaScript {
                if count <= 1 { Self.mediaKey(16) }
                else { BrowserMedia.log("toggle \(r.id): no own button reachable, not sending the play key (would hit another player)") }
            }
            BrowserMedia.log("toggle \(r.id) was=\(was) ax=\(viaAX) js=\(viaJS)")
            DispatchQueue.main.async {
                // Pressed again since: leave it. If the page's real state differed from our guess, correct the button.
                guard self.pressedAt[r.id] == stamp else { return }
                if was == guess { self.setShown(r.id, playing: !was) }
            }
            // Read the button back a moment later to correct the icon. NEVER press again here: pages update their
            // button late, and a second press undid the first (it paused, then played again, so you had to click twice).
            if viaAX, let btn = button {
                Thread.sleep(forTimeInterval: 0.6)
                let after = WebAX.label(btn)
                DispatchQueue.main.async {
                    guard self.pressedAt[r.id] == stamp, let after, after != before else { return }
                    self.setShown(r.id, playing: after.hasPrefix("pause"))
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { self.refresh() }
    }

    /// Shows a tab as playing or paused at once (and keeps it that way for a moment while the page catches up).
    private func setShown(_ id: String, playing p: Bool) {
        forced[id] = p; pressedAt[id] = pressedAt[id] ?? Date()
        if let i = others.firstIndex(where: { $0.id == id }) { others[i].playing = p }
        if mainID == id { playing = p }
    }

    private static func key(_ code: CGKeyCode) {
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }
    func show(_ r: BrowserMedia.Result) { BrowserMedia.show(r); openedOutside() }

    /// Jumps to a point in the track (seconds).
    func seek(_ t: Double) {
        if app == "Spotify" || app == "Music" {
            // The bar jumps at once; the player is told in the background (a slow player never freezes the bar).
            position = t; lastAction = Date()
            let name = app
            browserQueue.async {
                var err: NSDictionary?
                NSAppleScript(source: "tell application \"\(name)\" to set player position to \(t)")?.executeAndReturnError(&err)
                if err != nil { BrowserMedia.log("seek \(name): \(err?["NSAppleScriptErrorMessage"] ?? "failed")") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { BackgroundScript.expire(prefix: "player."); self.refresh() }
            }
            return
        }
        if let r = mainResult { seek(r, to: t) }
    }
    func seek(_ r: BrowserMedia.Result, to t: Double) {
        // The bar jumps at once; the page catches up in the background, so nothing freezes while you scrub.
        if let i = others.firstIndex(where: { $0.id == r.id }) { others[i].position = t }
        if mainID == r.id { position = t }
        if var f = ax[r.id] { f.found.pos = t; f.at = Date(); ax[r.id] = f }
        let slider = ax[r.id]?.found.slider
        // Every way of jumping talks to the browser, so all of it runs in the background; the bar already moved.
        browserQueue.async { [weak self] in
            // Desktop apps (Apple Podcasts, Spotify, Music…): their own seek, then macOS's, then the app's slider.
            if r.isNative, NativeMedia.seek(r, to: t) { return }
            if BrowserMedia.seek(r, to: t) { DispatchQueue.main.async { self?.seekBlocked = false }; return }
            // No JavaScript needed: the page's slider first, then reopen the same video at that time.
            let ok = WebAX.seek(slider, to: t) || BrowserMedia.seekByURL(r, to: t)
            DispatchQueue.main.async { self?.seekBlocked = false; if !ok { BrowserMedia.log("seek \(r.id): every way failed") } }
        }
    }
    func skip(_ r: BrowserMedia.Result, forward: Bool) {
        let b = forward ? ax[r.id]?.found.next : ax[r.id]?.found.prev
        // The bar answers at once: it shows "playing" and the time back at the start, while the player catches up.
        pressedAt[r.id] = Date()
        setShown(r.id, playing: true)
        if let i = others.firstIndex(where: { $0.id == r.id }) { others[i].position = 0 }
        if mainID == r.id { position = 0 }
        let count = others.count
        // The slow part (talking to the player) runs in the background, so the bar never waits for it.
        browserQueue.async { [weak self] in
            guard let self else { return }
            var viaSystem = false
            if r.isNative, b == nil, SystemNowPlaying.shared.track?.bundle == r.bundle, SystemNowPlaying.shared.available {
                SystemNowPlaying.shared.send(forward ? 4 : 5); viaSystem = true
            }
            let done = viaSystem || (r.isNative ? (WebAX.press(b) || NativeMedia.command(r, forward ? "next track" : "previous track"))
                                  : (BrowserMedia.skip(r, forward: forward) || WebAX.press(b)))
            if !done && count <= 1 { Self.mediaKey(forward ? 17 : 18) }
        }
        laterSkip()
    }

    private func applyBrowser(_ found: BrowserMedia.Result?) {
        guard let found else {
            // One empty read (the browser busy right after a click) shouldn't make the card blink away.
            if app == "Browser", Date().timeIntervalSince(lastSeen) < 4 { return }
            if app == "Browser" { title = ""; artist = ""; app = ""; duration = 0; artwork = nil; artURL = ""; playing = false }
            return
        }
        lastSeen = Date()
        var m = found
        let key = m.id + "|" + m.title
        if m.duration > 0 { lengths[key] = m.duration }
        else if let d = lengths[key] { m.duration = d }   // same track as before: the bar shows at once
        let changed = m.title != title
        title = m.title; artist = m.artist; app = "Browser"; playing = m.playing
        position = changed ? m.position : Self.smooth(position, m.position, playing: m.playing); duration = m.duration
        jsHint = m.needsJS
        if !m.artwork.isEmpty { loadArt(m.artwork) } else if changed { artwork = nil; artURL = "" }
        if changed { onTrackChange?(title, artist) }
    }

    private var lastSeen = Date.distantPast
    private var lengths: [String: Double] = [:]
    private var artistCache: [String: String] = [:]

    /// YouTube's public "oEmbed" info gives the channel (the artist for music) for a video id.
    private func fetchArtist(_ id: String) {
        if let a = artistCache[id] { artist = a; return }
        guard let u = URL(string: "https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=\(id)") else { return }
        URLSession.shared.dataTask(with: u) { [weak self] d, _, _ in
            guard let d, let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  var name = o["author_name"] as? String else { return }
            name = name.replacingOccurrences(of: " - Topic", with: "")
            DispatchQueue.main.async {
                guard let self else { return }
                self.artistCache[id] = name
                if self.app == "Browser" { self.artist = name }
            }
        }.resume()
    }

    /// Asks Spotify or Music directly. Returns true if one of them is the thing playing.
    @discardableResult
    private func refreshScripts() -> Bool {
        for player in ["Spotify", "Music"] {
            guard NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == player }) else { continue }
            let extra = player == "Spotify"
                ? "((duration of current track) / 1000) & \"\\n\" & (artwork url of current track)"
                : "(duration of current track) & \"\\n\""
            let src = """
            tell application "\(player)"
              if player state is stopped then return ""
              return (name of current track) & "\\n" & (artist of current track) & "\\n" & (player state as string) & "\\n" & (player position) & "\\n" & \(extra)
            end tell
            """
            // Asked in the background (osascript), never on the main thread: waiting for the answer froze the app.
            let (text, at) = BackgroundScript.latest("player.\(player)", src)
            // Just pressed play / next: keep what's showing until an answer from after the press comes in.
            if let at, at < lastAction { if app == player { return true }; continue }
            if let out = text, !out.isEmpty {
                let p = out.components(separatedBy: "\n")
                func at(_ i: Int) -> String { p.count > i ? p[i] : "" }
                let changed = at(0) != title
                title = at(0); artist = at(1); playing = at(2) == "playing"; app = player
                let read = Double(at(3).replacingOccurrences(of: ",", with: ".")) ?? 0
                position = changed ? read : Self.smooth(position, read, playing: playing)
                duration = Double(at(4).replacingOccurrences(of: ",", with: ".")) ?? 0
                loadArt(at(5))
                if changed, !title.isEmpty { onTrackChange?(title, artist) }
                return playing || BrowserMedia.audioPlayingProcess() == nil
            }
        }
        return false
    }

    private func loadArt(_ url: String) {
        guard url != artURL else { return }
        if let img = thumbs[url] { artURL = url; artwork = img; return }   // a picture macOS gave us
        artURL = url; artwork = nil
        guard let u = URL(string: url), !url.isEmpty else { return }
        URLSession.shared.dataTask(with: u) { d, _, _ in
            guard let d, let img = NSImage(data: d) else { return }
            DispatchQueue.main.async { if self.artURL == url { self.artwork = img } }
        }.resume()
    }

    /// Spotify and Music are told directly (AppleScript), so the command can never land on a different player
    /// (the system play key goes to whichever app macOS thinks is playing, e.g. a YouTube tab). The key is the fallback.
    private func appCommand(_ verb: String, key: Int32) {
        let name = app
        guard name == "Spotify" || name == "Music" else { Self.mediaKey(key); return }
        browserQueue.async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"\(name)\" to \(verb)")?.executeAndReturnError(&err)
            if err != nil { DispatchQueue.main.async { Self.mediaKey(key) } }
        }
    }
    func playPause() {
        if app == "Browser", let r = mainResult { toggle(r); return }
        appCommand("playpause", key: 16); playing.toggle(); later()
    }
    func next() { if app == "Browser", let r = mainResult { skip(r, forward: true) } else { appCommand("next track", key: 17); playing = true; position = 0; laterSkip() } }
    func previous() { if app == "Browser", let r = mainResult { skip(r, forward: false) } else { appCommand("previous track", key: 18); playing = true; position = 0; laterSkip() } }
    func openApp() {
        openedOutside()
        if app == "Browser" { if let r = mainResult { BrowserMedia.show(r) } else { BrowserMedia.focusPlayingBrowser() }; return }
        if app == "Spotify" || app == "Music", let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app == "Spotify" ? "com.spotify.client" : "com.apple.Music") {
            NSWorkspace.shared.open(url)
        }
    }

    /// One player as the hover bar shows it.
    struct MediaCard: Identifiable {
        let id: String; let title: String; let subtitle: String
        let art: NSImage?; let icon: NSImage?; let playing: Bool
        let open: () -> Void; let prev: () -> Void; let play: () -> Void; let next: () -> Void
    }
    /// Everything that is playing (all apps and tabs at once), or the one paused player when nothing is.
    var hoverCards: [MediaCard] {
        var all: [MediaCard] = []
        if app != "Browser", !title.isEmpty {
            all.append(MediaCard(id: "main", title: title, subtitle: app.hasPrefix("sound:") ? String(app.dropFirst(6)) : app, art: artwork, icon: appIcon, playing: playing,
                                 open: { self.openApp() }, prev: { self.previous() }, play: { self.playPause() }, next: { self.next() }))
        }
        for r in others {
            all.append(MediaCard(id: r.id, title: r.title.isEmpty ? r.browser : r.title,
                                 subtitle: r.artist.isEmpty ? r.browser : (r.isNative ? "\(r.artist) · \(r.browser)" : r.artist),
                                 art: thumbs[r.artwork] ?? (r.id == mainResult?.id ? artwork : nil), icon: BrowserMedia.appIcon(r), playing: isPlaying(r),
                                 open: { self.show(r) }, prev: { self.skip(r, forward: false) }, play: { self.toggle(r) }, next: { self.skip(r, forward: true) }))
        }
        let on = all.filter(\.playing)
        let shown = on.isEmpty ? Array(all.prefix(1)) : on
        // Favourite players (Settings ▸ Hover bar ▸ Favourite players) come first.
        let favs = (Prefs.d.string(forKey: "pinnedPlayers") ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        func rank(_ c: MediaCard) -> Int { favs.firstIndex { c.subtitle.lowercased().contains($0) } ?? favs.count }
        return Array(shown.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element).prefix(3))
    }
    var anyPlaying: Bool { playing || others.contains { isPlaying($0) } }

    private var lastAction = Date.distantPast
    /// After play/pause: one look a moment later. (A refresh reads the browser on the main thread, so it must
    /// never run right after a press, or the buttons freeze while it works.)
    private func later() {
        lastAction = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { BackgroundScript.expire(prefix: "player."); self.refresh() }
    }
    /// After next/back: look again soon and keep looking for a few seconds, so the new song's name and time show as
    /// soon as the player has them. Each look waits for the last to finish and leaves a gap of three times as long as it took,
    /// so a slow read can never keep the main thread (and the buttons) busy.
    private var skipLooks = 0
    private func laterSkip() {
        lastAction = Date(); axRetries = 0
        let first = skipLooks == 0
        skipLooks = 6
        guard first else { return }
        func look(after delay: Double) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.skipLooks > 0 else { self?.skipLooks = 0; return }
                self.skipLooks -= 1
                let t0 = Date()
                BackgroundScript.expire(prefix: "player.")
                self.refresh()
                look(after: max(0.3, 3 * Date().timeIntervalSince(t0)))
            }
        }
        look(after: 0.2)
    }

    private static func mediaKey(_ key: Int32) {
        func post(_ down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = Int((key << 16) | ((down ? 0xA : 0xB) << 8))
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
        post(true); post(false)
    }
}

// MARK: - Desktop media apps (Podcasts, VLC, TV, QuickTime, anything making sound)

/// Players that are apps, not browser tabs. Each becomes a card the same way a tab does, found by the app's own
/// play button (accessibility) or its AppleScript, so Apple Podcasts and any other app work without special code per app.
enum NativeMedia {
    private static let known: [(bundle: String, name: String)] = [
        ("com.apple.podcasts", "Podcasts"), ("com.apple.Music", "Music"), ("com.spotify.client", "Spotify"), ("com.apple.TV", "TV"),
        ("com.apple.QuickTimePlayerX", "QuickTime Player"), ("org.videolan.vlc", "VLC"), ("com.colliderli.iina", "IINA"),
        ("com.apple.iBooksX", "Books"), ("com.amazon.music", "Amazon Music"), ("com.tidal.desktop", "TIDAL"),
        ("com.deezer.Deezer", "Deezer"), ("com.apple.VoiceMemos", "Voice Memos"), ("com.apple.Safari.WebApp", "Web App"),
    ]
    /// Calls and chat apps hold the audio too; they are not "playing media".
    private static let ignored = ["us.zoom", "com.microsoft.teams", "com.tinyspeck", "com.apple.FaceTime", "com.hnc.Discord", "com.loom", "com.apple.systempreferences"]
    private static var sticky: [String: Date] = [:]

    private static func audioPIDs() -> Set<pid_t> {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess, let d = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        var out = Set<pid_t>()
        for (pid, list) in d where list.contains(where: { (($0["AssertName"] as? String) ?? "").lowercased().contains("audio") }) { out.insert(pid_t(truncating: pid)) }
        return out
    }

    /// Every running desktop player: known media apps, plus any other app that is making sound.
    static func scan(excluding: Set<String>) -> [BrowserMedia.Result] {
        let audible = audioPIDs(), me = ProcessInfo.processInfo.processIdentifier
        var out: [BrowserMedia.Result] = []
        for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular && a.processIdentifier != me {
            guard let bundle = a.bundleIdentifier, !excluding.contains(bundle), !BrowserMedia.isBrowser(bundle), !BrowserMedia.isAppShell(bundle),
                  !ignored.contains(where: { bundle.hasPrefix($0) }) else { continue }
            let k = known.first { $0.bundle == bundle }
            let sound = audible.contains(a.processIdentifier)
            guard k != nil || (sound && !bundle.hasPrefix("com.apple.")) else { continue }
            let name = k?.name ?? a.localizedName ?? "App"
            var r = BrowserMedia.Result(title: name, artist: "", playing: sound, position: 0, duration: 0, artwork: "", needsJS: false)
            r.browser = name; r.url = "native:\(bundle)"; r.pwa = a.processIdentifier; r.bundle = bundle
            WebAX.nativePids.insert(a.processIdentifier)
            out.append(r)
        }
        return out
    }

    /// Candidates that are really playing stay as cards; a paused one stays for 5 minutes (so you can press play again), then goes.
    static func keep(_ l: [BrowserMedia.Result], playing: (BrowserMedia.Result) -> Bool) -> [BrowserMedia.Result] {
        let now = Date()
        return l.filter { r in
            guard r.isNative else { return true }
            if playing(r) { sticky[r.id] = now; return true }
            if let t = sticky[r.id], now.timeIntervalSince(t) < 300 { return true }
            return false
        }
    }

    /// Jumps to a time (seconds). Spotify and Music have a player position; any other app that macOS lists as
    /// the now-playing one (Apple Podcasts…) gets the system's seek command.
    static func seek(_ r: BrowserMedia.Result, to t: Double) -> Bool {
        if r.bundle == "com.spotify.client" || r.bundle == "com.apple.Music" {
            var err: NSDictionary?
            NSAppleScript(source: "tell application id \"\(r.bundle)\" to set player position to \(t)")?.executeAndReturnError(&err)
            if err == nil { return true }
        }
        if SystemNowPlaying.shared.track?.bundle == r.bundle, SystemNowPlaying.shared.available {
            SystemNowPlaying.shared.seek(t); return true
        }
        return false
    }

    /// An AppleScript command for apps that have one ("playpause", "next track"…). False when the app doesn't understand it.
    static func command(_ r: BrowserMedia.Result, _ verb: String) -> Bool {
        var err: NSDictionary?
        NSAppleScript(source: "tell application id \"\(r.bundle)\" to \(verb)")?.executeAndReturnError(&err)
        return err == nil
    }
}

// MARK: - Timer & stopwatch

final class TimerModel: ObservableObject {
    enum Mode: String { case timer = "Timer", stopwatch = "Stopwatch" }
    @Published var mode: Mode = .timer
    @Published var remaining: TimeInterval = 0
    @Published var elapsed: TimeInterval = 0
    @Published var running = false
    @Published var finished = false
    private var tick: Timer?
    var onFinish: (() -> Void)?
    private var lastTick = Date()
    private static let logTicks = UserDefaults.standard.bool(forKey: "debugTicks")

    var isActive: Bool { running || remaining > 0 || elapsed > 0 }
    var display: String { Self.format(mode == .timer ? remaining : elapsed) }

    func start(minutes: Double) {
        mode = .timer; remaining = minutes * 60; elapsed = 0; finished = false; resume()
    }

    func startStopwatch() { mode = .stopwatch; elapsed = 0; remaining = 0; finished = false; resume() }

    func resume() {
        running = true; lastTick = Date()
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.step() }
    }

    func pause() { running = false; tick?.invalidate() }
    func reset() { pause(); remaining = 0; elapsed = 0; finished = false }

    private func step() {
        let now = Date(); let dt = now.timeIntervalSince(lastTick); lastTick = now
        if mode == .stopwatch { elapsed += dt; return }
        remaining = max(0, remaining - dt)
        if remaining == 0 {
            pause(); finished = true
            NSSound(named: "Glass")?.play()
            onFinish?()
        }
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }

    func openClock() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.clock") { NSWorkspace.shared.open(url); openedOutside() }
    }
}

// MARK: - Battery, Wi-Fi, Bluetooth

final class SystemModel: ObservableObject {
    @Published var battery: Int?
    @Published var charging = false
    @Published var wifiOn = false
    @Published var wifiName: String?
    @Published var bluetoothOn = false
    @Published var awake = false
    @Published var dark = false
    @Published var brightness: Double?
    @Published var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published var lowPowerBusy = false
    private var powerObserver: NSObjectProtocol?

    /// Low Power Mode on or off for the Mac. macOS asks for your password (or Touch ID) each time.
    func setLowPower(_ on: Bool) {
        if powerObserver == nil {
            powerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
                self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
        lowPowerBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            // After the one-time setup this runs without a password: sudo is allowed to run exactly
            // "pmset -a lowpowermode 0/1" for this user, nothing else.
            if Self.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "lowpowermode", on ? "1" : "0"]) != 0 {
                Self.setUpLowPowerOnce(on)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.lowPowerBusy = false
                self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
    private var assertion: IOPMAssertionID = 0

    @discardableResult
    private static func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit(); return p.terminationStatus
    }

    /// Asks for the password one time: switches Low Power Mode and adds a rule that lets this user
    /// run only "pmset -a lowpowermode 0" or "1" without a password from now on.
    private static func setUpLowPowerOnce(_ on: Bool) {
        let user = NSUserName()
        let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1\n"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("melcolm-lowpower-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ruleFile = dir.appendingPathComponent("rule"), script = dir.appendingPathComponent("setup.sh")
        try? rule.write(to: ruleFile, atomically: true, encoding: .utf8)
        let sh = """
        #!/bin/sh
        /usr/bin/pmset -a lowpowermode \(on ? 1 : 0)
        /usr/sbin/visudo -cf '\(ruleFile.path)' && /usr/bin/install -m 440 -o root -g wheel '\(ruleFile.path)' /etc/sudoers.d/melcolm-lowpower
        """
        try? sh.write(to: script, atomically: true, encoding: .utf8)
        run("/usr/bin/osascript", ["-e", "do shell script \"/bin/sh '\(script.path)'\" with administrator privileges with prompt \"Melcolm needs your password once so Low Power Mode can be switched with one click from now on.\""])
        try? FileManager.default.removeItem(at: dir)
    }

    func refresh() {
        refreshPower()
        let wifi = CWWiFiClient.shared().interface()
        wifiOn = wifi?.powerOn() ?? false
        wifiName = wifi?.ssid()
        bluetoothOn = IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
        dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        brightness = Brightness.get().map(Double.init)
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    func refreshPower() {
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
           let first = list.first,
           let d = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any] {
            battery = d[kIOPSCurrentCapacityKey] as? Int
            let c = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            if c != charging { charging = c }
        }
    }

    func toggleBluetooth() {
        typealias SetPower = @convention(c) (Int32) -> Void
        if let h = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY),
           let f = dlsym(h, "IOBluetoothPreferenceSetControllerPowerState") {
            unsafeBitCast(f, to: SetPower.self)(bluetoothOn ? 0 : 1)
            bluetoothOn.toggle()
        } else { Self.open("com.apple.BluetoothSettings") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refresh() }
    }

    /// Keeps the screen from sleeping until turned off again.
    func toggleAwake() {
        if awake { IOPMAssertionRelease(assertion) }
        else { IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                           IOPMAssertionLevel(kIOPMAssertionLevelOn), "Melcolm Keep Awake" as CFString, &assertion) }
        awake.toggle()
    }

    func toggleDark() {
        var err: NSDictionary?
        NSAppleScript(source: "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")?
            .executeAndReturnError(&err)
        if err == nil { dark.toggle() }
    }

    func setBrightness(_ v: Double) { brightness = v; Brightness.set(Float(v)) }

    static func screenshot() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")); openedOutside()
    }

    func toggleWifi() {
        try? CWWiFiClient.shared().interface()?.setPower(!wifiOn)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.refresh() }
    }

    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url); openedOutside() }
    }
}

/// Built-in screen brightness via the private DisplayServices framework (external monitors don't support it).
enum Brightness {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static var builtIn: UInt32? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8); var n: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static func get() -> Float? {
        guard let lib, let f = dlsym(lib, "DisplayServicesGetBrightness"), let d = builtIn else { return nil }
        var v: Float = 0
        return unsafeBitCast(f, to: Get.self)(d, &v) == 0 ? v : nil
    }

    static func set(_ v: Float) {
        guard let lib, let f = dlsym(lib, "DisplayServicesSetBrightness"), let d = builtIn else { return }
        _ = unsafeBitCast(f, to: Set.self)(d, v)
    }
}


/// Finds what a web browser (or a web app like YouTube Music) is playing, by reading tab titles
/// and, when the browser allows it, the page's media info (artist, artwork, progress).
enum BrowserMedia {
    static var debugAX: Bool { UserDefaults.standard.bool(forKey: "debugAX") }
    struct Result { var title: String; var artist: String; var playing: Bool; var position: Double; var duration: Double; var artwork: String; var needsJS: Bool; var videoID = ""; var browser = ""; var window = 0; var tab = 0; var url = ""; var knownState = false; var generic = false; var pwa: pid_t = 0; var bundle = ""
        var id: String { "\(browser)|\(url)" }
        /// A desktop app (Podcasts, VLC, TV…), not a browser tab.
        var isNative: Bool { url.hasPrefix("native:") } }
    static func isSite(_ s: String) -> Bool { s.isEmpty || sites.contains { $0.caseInsensitiveCompare(s) == .orderedSame } }
    static func videoID(_ url: String) -> String {
        guard url.contains("youtube.com"), let c = URLComponents(string: url), let v = c.queryItems?.first(where: { $0.name == "v" })?.value else { return "" }
        return v
    }

    private struct Browser { let name: String; let bundle: String; let safari: Bool }
    private static let browsers = [
        Browser(name: "Google Chrome", bundle: "com.google.Chrome", safari: false),
        Browser(name: "Brave Browser", bundle: "com.brave.Browser", safari: false),
        Browser(name: "Microsoft Edge", bundle: "com.microsoft.edgemac", safari: false),
        Browser(name: "Arc", bundle: "company.thebrowser.Browser", safari: false),
        Browser(name: "Chromium", bundle: "org.chromium.Chromium", safari: false),
        Browser(name: "Safari", bundle: "com.apple.Safari", safari: true),
    ]
    private static let sites = ["YouTube Music", "YouTube", "Spotify", "SoundCloud", "Apple Music", "TIDAL", "Deezer", "Bandcamp", "Pandora", "Twitch", "Vimeo", "Amazon Music"]
    private static let mediaHosts = ["youtube.com", "spotify.com", "soundcloud.com", "music.apple.com", "tidal.com", "deezer.com", "bandcamp.com", "pandora.com", "twitch.tv", "vimeo.com", "music.amazon"]

    /// Chrome / Edge / Brave "installed apps" (like the YouTube Music app) are their own little apps.
    static func bundle(of r: Result) -> String { r.isNative ? r.bundle : (browsers.first { $0.name == r.browser }?.bundle ?? "") }
    static func isBrowser(_ bundle: String) -> Bool { browsers.contains { $0.bundle == bundle } }
    static func isAppShell(_ bundle: String) -> Bool {
        bundle.hasPrefix("com.google.Chrome.app.") || bundle.hasPrefix("com.microsoft.edgemac.app.") || bundle.hasPrefix("com.brave.Browser.app.")
    }

    /// On-screen rectangles of those app windows, so a browser window can be matched to its app.
    static func appWindows() -> [(pid: pid_t, rect: CGRect)] {
        let pids = Set(NSWorkspace.shared.runningApplications.filter { isAppShell($0.bundleIdentifier ?? "") }.map(\.processIdentifier))
        guard !pids.isEmpty, let arr = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return arr.compactMap { d in
            guard let pid = d[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  (d[kCGWindowLayer as String] as? Int) == 0, let bd = d[kCGWindowBounds as String],
                  let r = CGRect(dictionaryRepresentation: bd as! CFDictionary), r.width > 100 else { return nil }
            return (pid, r)
        }
    }

    private static var lastAudible = Date.distantPast
    /// "Is sound playing" with a few seconds of memory, so a brief gap doesn't flip every card.
    static func audibleNow() -> Bool {
        if audioPlayingProcess() != nil { lastAudible = Date() }
        return Date().timeIntervalSince(lastAudible) < 4
    }

    /// pid of a process holding a "Playing audio" power assertion (what Chrome/Safari do while sound plays).
    static func audioPlayingProcess() -> pid_t? {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess, let d = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return nil }
        let ids = Set(browsers.map(\.bundle))
        for (pid, list) in d where list.contains(where: { ($0["AssertName"] as? String) == "Playing audio" }) {
            if let b = NSRunningApplication(processIdentifier: pid_t(truncating: pid))?.bundleIdentifier,
               ids.contains(b) || isAppShell(b) { return pid_t(truncating: pid) }
        }
        return nil
    }

    /// Any app (not just a browser) holding a "Playing audio" assertion, skipping macOS's own audio helpers.
    static func anyAudioProcess() -> pid_t? {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess, let d = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return nil }
        let me = ProcessInfo.processInfo.processIdentifier
        for (pid, list) in d where list.contains(where: { ($0["AssertName"] as? String) == "Playing audio" }) {
            let p = pid_t(truncating: pid)
            guard p != me, let a = NSRunningApplication(processIdentifier: p), a.activationPolicy == .regular,
                  !(a.bundleIdentifier ?? "").hasPrefix("com.apple.") || a.bundleIdentifier == "com.apple.Safari" || a.bundleIdentifier == "com.apple.QuickTimePlayerX" || a.bundleIdentifier == "com.apple.TV" || a.bundleIdentifier == "com.apple.podcasts"
            else { continue }
            return p
        }
        return nil
    }

    private static var iconCache: [String: NSImage] = [:]
    /// The logo of the app a player lives in (Chrome, Safari, Podcasts, VLC…), shown on its card.
    static func appIcon(_ r: Result) -> NSImage? {
        let key = r.pwa != 0 ? "pid\(r.pwa)" : r.browser
        if let i = iconCache[key] { return i }
        var img: NSImage?
        if r.pwa != 0, let a = NSRunningApplication(processIdentifier: r.pwa) { img = a.icon }
        if img == nil {
            let bundle = r.isNative ? r.bundle : browsers.first(where: { $0.name == r.browser })?.bundle
            if let bundle, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) { img = NSWorkspace.shared.icon(forFile: u.path) }
        }
        if let img { iconCache[key] = img }
        return img
    }

    static func focusPlayingBrowser() {
        if let pid = audioPlayingProcess() { NSRunningApplication(processIdentifier: pid)?.activate() }
    }

    static func log(_ m: String) {
        guard UserDefaults.standard.bool(forKey: "debugLog") else { return }
        let line = "\(Date()) \(m)\n"
        if let h = FileHandle(forWritingAtPath: "/tmp/melcolm-np.log") { h.seekToEndOfFile(); h.write(Data(line.utf8)); h.closeFile() } else { try? line.write(toFile: "/tmp/melcolm-np.log", atomically: true, encoding: .utf8) }
    }

    /// Every media tab or web-app window (e.g. the YouTube Music Chrome app), playing ones first.
    static func scan() -> [Result] {
        let audible = audibleNow()
        let appWins = appWindows()
        var all: [(Result, Int)] = []
        var needsJS = false
        for b in browsers {
            guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == b.bundle }) else { continue }
            let nameExpr = b.safari ? "name of t" : "title of t"
            let src = """
            set out to ""
            set sep to (ASCII character 9)
            tell application "\(b.name)"
              set wi to 0
              repeat with w in windows
                set wi to wi + 1
                set ti to 0
                set bb to bounds of w
                set bs to ((item 1 of bb) as text) & "," & ((item 2 of bb) as text) & "," & ((item 3 of bb) as text) & "," & ((item 4 of bb) as text)
                repeat with t in tabs of w
                  set ti to ti + 1
                  set out to out & wi & sep & ti & sep & (\(nameExpr)) & sep & (URL of t) & sep & bs & linefeed
                end repeat
              end repeat
            end tell
            return out
            """
            // The tab list comes from a background osascript (it took ~270 ms on the main thread every 3 s,
            // which is what made Settings and the panel feel laggy). The answer is at most a few seconds old.
            let text = BackgroundScript.latest("tabs.\(b.name)", src).text
            log("\(b.name) audible=\(audible) text=\(String(describing: text?.prefix(400)))")
            guard let text else { continue }
            for line in text.split(separator: "\n") {
                let f = line.components(separatedBy: "\t")
                guard f.count >= 4, let wi = Int(f[0]), let ti = Int(f[1]) else { continue }
                let url = f[3]
                guard mediaHosts.contains(where: { url.contains($0) }) else { continue }
                // YouTube Studio and other dashboards are not players.
                guard !url.contains("studio.youtube.com"), !url.contains("accounts.") else { continue }
                var (title, site) = clean(f[2]); var generic = false
                let vid = videoID(url)
                // YouTube Music often titles the page just "YouTube Music"; the video id still says what it is.
                if sites.contains(where: { $0.caseInsensitiveCompare(title) == .orderedSame }) {
                    guard !vid.isEmpty else { continue }
                    site = title; title = ""; generic = true
                }
                guard !title.isEmpty || !vid.isEmpty else { continue }
                var r = Result(title: title, artist: site, playing: false, position: 0, duration: 0, artwork: "", needsJS: false)
                r.videoID = vid; r.generic = generic; r.browser = b.name; r.window = wi; r.tab = ti; r.url = url
                if f.count >= 5 {
                    let n = f[4].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                    if n.count == 4 {
                        let rect = CGRect(x: n[0], y: n[1], width: n[2] - n[0], height: n[3] - n[1])
                        if let hit = appWins.first(where: { abs($0.rect.minX - rect.minX) < 4 && abs($0.rect.minY - rect.minY) < 4 && abs($0.rect.width - rect.width) < 4 }) { r.pwa = hit.pid }
                    }
                }
                // The installed app (e.g. YouTube Music) keeps the plain page title; find it by name.
                if r.pwa == 0, generic, !b.safari,
                   let shell = NSWorkspace.shared.runningApplications.first(where: { isAppShell($0.bundleIdentifier ?? "") && $0.localizedName?.caseInsensitiveCompare(site) == .orderedSame }) {
                    r.pwa = shell.processIdentifier
                }
                if !vid.isEmpty { r.artwork = "https://i.ytimg.com/vi/\(vid)/hqdefault.jpg" }
                if let js = mediaInfo(b, wi, ti) {
                    if !js.title.isEmpty { r.title = js.title }
                    if !js.artist.isEmpty { r.artist = js.artist }
                    if !js.art.isEmpty { r.artwork = js.art }
                    r.position = js.pos; r.duration = js.dur; r.playing = js.playing; r.knownState = true
                } else { needsJS = true }
                let score = (r.playing ? 8 : 0) + (r.generic ? 0 : 4) + (url.contains("watch") || url.contains("/track") || url.contains("/album") ? 2 : 0) + (b.safari ? 0 : 1)
                all.append((r, score))
            }
        }
        var list = all.sorted { $0.1 > $1.1 }.map(\.0)
        log("results \(list.map { "\($0.title)|pwa=\($0.pwa)|play=\($0.playing)" }) appWins=\(appWins.map { "\($0.pid):\($0.rect)" })")
        // Without page access we only know that *something* in the browser is making sound.
        // YouTube Music only puts the song in the page title while it plays.
        if audible, !list.contains(where: \.playing), !list.isEmpty, !list[0].generic || list.count == 1 { list[0].playing = true }
        for i in list.indices { list[i].needsJS = needsJS && !list[i].knownState }
        return list
    }

    /// JavaScript that picks the real player on a page: a loaded one, the one playing first, then the longest
    /// (pages like YouTube keep small preview and ad videos in the document too). Leaves it in `v`.
    static let pickMedia = "var m=Array.prototype.slice.call(document.querySelectorAll('video,audio')).filter(function(x){return isFinite(x.duration)&&x.duration>0});m.sort(function(a,b){return (a.paused-b.paused)||(b.duration-a.duration)});var v=m[0]||document.querySelector('video,audio');"

    /// Plays or pauses one particular tab (needs the browser's JavaScript-from-Apple-Events setting).
    static func togglePlay(_ r: Result) -> Bool {
        guard !r.isNative else { return false }
        // Press the site's own Play/Pause button first (YouTube Music and YouTube re-pause the video
        // a second later if only the <video> is played, because their player still thinks it's paused).
        let js = "(function(){var b=document.querySelector('ytmusic-player-bar #play-pause-button,.ytp-play-button,[data-testid=control-button-playpause]');if(b){b.click();return 'ok'}\(Self.pickMedia)if(!v)return 'no';if(v.paused){v.play()}else{v.pause()}return 'ok'})()"
        let src = r.browser == "Safari"
            ? "tell application \"Safari\" to do JavaScript \"\(js)\" in tab \(r.tab) of window \(r.window)"
            : "tell application \"\(r.browser)\" to tell tab \(r.tab) of window \(r.window) to execute javascript \"\(js)\""
        var err: NSDictionary?
        return NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue == "ok"
    }

    static func seek(_ r: Result, to t: Double) -> Bool {
        guard !r.isNative else { return false }
        let js = "(function(){\(Self.pickMedia)if(!v)return 'no';v.currentTime=\(t);return 'ok'})()"
        let src = r.browser == "Safari"
            ? "tell application \"Safari\" to do JavaScript \"\(js)\" in tab \(r.tab) of window \(r.window)"
            : "tell application \"\(r.browser)\" to tell tab \(r.tab) of window \(r.window) to execute javascript \"\(js)\""
        var err: NSDictionary?
        let out = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue
        log("js seek \(r.browser) w\(r.window) t\(r.tab) pwa=\(r.pwa) → \(out ?? "nil") \(err?["NSAppleScriptErrorMessage"] ?? "")")
        return out == "ok"
    }

    /// Jump without page JavaScript: point the tab at the same video with "&t=<seconds>".
    /// Chrome and Safari let AppleScript set a tab's address with no extra setting turned on.
    static func seekByURL(_ r: Result, to t: Double) -> Bool {
        guard !r.isNative, !r.videoID.isEmpty, !r.url.isEmpty, r.window > 0, r.tab > 0,
              var c = URLComponents(string: r.url) else { return false }
        var q = (c.queryItems ?? []).filter { $0.name != "t" && $0.name != "start" }
        q.append(URLQueryItem(name: "t", value: "\(Int(t))s"))
        c.queryItems = q
        guard let u = c.url?.absoluteString.replacingOccurrences(of: "\"", with: "%22") else { return false }
        let src = r.browser == "Safari"
            ? "tell application \"Safari\" to set URL of tab \(r.tab) of window \(r.window) to \"\(u)\""
            : "tell application \"\(r.browser)\" to set URL of tab \(r.tab) of window \(r.window) to \"\(u)\""
        var err: NSDictionary?
        var ok = false
        DispatchQueue.main.sync { NSAppleScript(source: src)?.executeAndReturnError(&err); ok = err == nil }
        log("url seek \(r.browser) w\(r.window) t\(r.tab) → \(ok) \(err?["NSAppleScriptErrorMessage"] ?? "")")
        return ok
    }

    /// Next / previous track inside one tab (YouTube Music and YouTube buttons).
    static func skip(_ r: Result, forward: Bool) -> Bool {
        guard !r.isNative else { return false }
        let sel = forward ? ".next-button,.ytp-next-button" : ".previous-button,.ytp-prev-button"
        let js = "(function(){var b=document.querySelector('\(sel)');if(!b)return 'no';b.click();return 'ok'})()"
        let src = r.browser == "Safari"
            ? "tell application \"Safari\" to do JavaScript \"\(js)\" in tab \(r.tab) of window \(r.window)"
            : "tell application \"\(r.browser)\" to tell tab \(r.tab) of window \(r.window) to execute javascript \"\(js)\""
        var err: NSDictionary?
        return NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue == "ok"
    }

    /// The process that owns that tab: the installed web app, or the browser itself.
    static func pid(_ r: Result) -> pid_t? {
        if r.pwa != 0 { return r.pwa }
        guard let b = browsers.first(where: { $0.name == r.browser }), !b.safari else { return nil }
        return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == b.bundle }?.processIdentifier
    }

    /// Brings that tab (or web-app window) to the front.
    static func show(_ r: Result) {
        if r.pwa != 0, let a = NSRunningApplication(processIdentifier: r.pwa) {
            if let u = a.bundleURL { NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration()) }
            a.activate(options: [.activateAllWindows])
            return
        }
        let src = r.browser == "Safari"
            ? "tell application \"Safari\"\n set current tab of window \(r.window) to tab \(r.tab) of window \(r.window)\n set index of window \(r.window) to 1\n activate\n end tell"
            : "tell application \"\(r.browser)\"\n set active tab index of window \(r.window) to \(r.tab)\n set index of window \(r.window) to 1\n activate\n end tell"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
    }

    private static func clean(_ raw: String) -> (String, String) {
        var t = raw.trimmingCharacters(in: .whitespaces)
        t = t.replacingOccurrences(of: #"^\(\d+\)\s*"#, with: "", options: .regularExpression)
        for s in sites {
            for sep in [" | ", " - ", " – ", " · ", " • "] where t.lowercased().hasSuffix((sep + s).lowercased()) {
                return (String(t.dropLast((sep + s).count)), s)
            }
        }
        return (t, "")
    }

    private struct Info { var title: String; var artist: String; var art: String; var playing: Bool; var pos: Double; var dur: Double }

    /// The page's own media info. Needs "Allow JavaScript from Apple Events" turned on in the browser.
    private static func mediaInfo(_ b: Browser, _ w: Int, _ t: Int) -> Info? {
        let js = "(function(){var m=navigator.mediaSession&&navigator.mediaSession.metadata;var v=document.querySelector('video,audio');var a='';if(m&&m.artwork&&m.artwork.length){a=m.artwork[m.artwork.length-1].src}return JSON.stringify({t:m?m.title:'',a:m?m.artist:'',art:a,p:v?!v.paused:false,pos:v?v.currentTime:0,dur:v&&isFinite(v.duration)?v.duration:0})})()"
        let src = b.safari
            ? "tell application \"Safari\" to do JavaScript \"\(js)\" in tab \(t) of window \(w)"
            : "tell application \"\(b.name)\" to tell tab \(t) of window \(w) to execute javascript \"\(js)\""
        // Background osascript too: when the browser's JavaScript setting is off, each failed ask cost ~20 ms on the main thread.
        guard let out = BackgroundScript.latest("js.\(b.name).\(w).\(t)", src).text,
              let d = out.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return Info(title: o["t"] as? String ?? "", artist: o["a"] as? String ?? "", art: o["art"] as? String ?? "",
                    playing: o["p"] as? Bool ?? false, pos: (o["pos"] as? NSNumber)?.doubleValue ?? 0, dur: (o["dur"] as? NSNumber)?.doubleValue ?? 0)
    }
}


/// Runs AppleScript in its own osascript process on a background queue and keeps the latest answer.
/// Callers get the last answer straight away (never waiting), and a new one is fetched when it's
/// more than 2.5 s old. When an answer changes, `onUpdate` runs on the main thread.
enum BackgroundScript {
    private static let queue = DispatchQueue(label: "melcolm.osascript", qos: .utility, attributes: .concurrent)
    private static let lock = NSLock()
    private static var results: [String: (text: String?, at: Date)] = [:]
    private static var running = Set<String>()
    private static var stale = Set<String>()
    static var onUpdate: () -> Void = {}

    /// The last answer for `key` (nil until the first one comes in) and when it came in.
    static func latest(_ key: String, _ src: String) -> (text: String?, at: Date?) {
        lock.lock()
        let r = results[key], busy = running.contains(key), old = stale.contains(key)
        // A script that failed (e.g. the browser's JavaScript setting is off) is only retried every 30 s.
        // (Only page-JavaScript scripts: a tab list that failed once is asked again right away, or a song that is
        // playing could stay missing from the player for half a minute.)
        let wait: TimeInterval = r != nil && r?.text == nil && key.hasPrefix("js.") ? 30 : 2.5
        let due = !busy && (old || Date().timeIntervalSince(r?.at ?? .distantPast) > wait)
        if due { running.insert(key); stale.remove(key) }
        lock.unlock()
        if due {
            queue.async {
                let out = run(src)
                lock.lock(); let changed = results[key]?.text != out; results[key] = (out, Date()); running.remove(key); lock.unlock()
                if changed { DispatchQueue.main.async { onUpdate() } }
            }
        }
        guard let r, r.text != nil, Date().timeIntervalSince(r.at) < 15 else { return (nil, r?.at) }
        return (r.text, r.at)
    }

    /// Fetch these again on the next ask (after you press play, next…).
    static func expire(prefix: String) {
        lock.lock(); for k in results.keys where k.hasPrefix(prefix) { stale.insert(k) }; lock.unlock()
    }

    /// Runs the script and returns what it printed, or nil if it failed. Gives up after 8 s.
    static func run(_ src: String) -> String? {
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.standardInput = input; p.standardOutput = output; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        input.fileHandleForWriting.write(Data(src.utf8)); try? input.fileHandleForWriting.close()
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: killer)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); killer.cancel()
        guard p.terminationStatus == 0 else { return nil }
        var s = String(decoding: data, as: UTF8.self)
        if s.hasSuffix("\n") { s.removeLast() }   // osascript adds one newline at the end
        return s
    }
}
