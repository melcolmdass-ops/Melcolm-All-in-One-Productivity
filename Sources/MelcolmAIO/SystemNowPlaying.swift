import AppKit

/// What macOS itself says is playing (Apple Podcasts, News, any app): title, show, thumbnail, time, play state.
/// macOS blocks apps from reading that directly, so this runs the bundled open-source "mediaremote-adapter"
/// (BSD-3, see vendor/mediaremote-adapter) through /usr/bin/perl, which Apple signs and macOS lets read it.
/// If the helper isn't in the app, this does nothing and everything else keeps working.
final class SystemNowPlaying {
    static let shared = SystemNowPlaying()

    struct Track {
        var bundle = "", title = "", artist = "", album = ""
        var playing = false
        var duration: Double = 0, elapsed: Double = 0
        var at = Date()
        var artKey = ""            // key of the picture in NowPlayingModel.thumbs
        /// Where the bar is now: the reported time plus what has passed since (while it plays).
        var position: Double { min(duration > 0 ? duration : .infinity, elapsed + (playing ? Date().timeIntervalSince(at) : 0)) }
    }

    private(set) var track: Track?
    /// Called on the main thread when the track, its picture or its play state changes.
    var onChange: (() -> Void)?
    /// Called on the main thread with a new picture and its key, before `onChange`.
    var onArtwork: ((String, NSImage) -> Void)?

    private var process: Process?
    private var buffer = Data()
    private var info: [String: Any] = [:]
    private var lastArtTitle = ""
    private var restarts = 0
    private let queue = DispatchQueue(label: "melcolm.systemnowplaying")

    private var script: URL? { Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl") }
    private var framework: URL? { Bundle.main.resourceURL?.appendingPathComponent("MediaRemoteAdapter.framework") }
    var available: Bool { script != nil && framework.map { FileManager.default.fileExists(atPath: $0.path) } == true }

    func start() {
        guard process == nil, available, let script, let framework else { return }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path, "stream"]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard !d.isEmpty else { h.readabilityHandler = nil; return }
            self?.queue.async { self?.consume(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                guard let self else { return }
                self.process = nil
                self.restarts += 1
                if self.restarts < 6 { self.start() }
            }
        }
        do { try p.run(); process = p } catch { BrowserMedia.log("system now playing: could not start \(error)") }
    }

    private func consume(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex ..< nl]
            buffer.removeSubrange(buffer.startIndex ... nl)
            guard !line.isEmpty, let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = o["payload"] as? [String: Any] else { continue }
            if (o["diff"] as? Bool) == true {
                for (k, v) in payload { if v is NSNull { info[k] = nil } else { info[k] = v } }
            } else { info = payload.filter { !($0.value is NSNull) } }
            publish()
        }
    }

    private func publish() {
        var t = Track()
        t.bundle = info["bundleIdentifier"] as? String ?? ""
        t.title = info["title"] as? String ?? ""
        t.artist = info["artist"] as? String ?? ""
        t.album = info["album"] as? String ?? ""
        t.playing = info["playing"] as? Bool ?? false
        t.duration = (info["duration"] as? NSNumber)?.doubleValue ?? 0
        t.elapsed = (info["elapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let empty = t.bundle.isEmpty || (t.title.isEmpty && t.artist.isEmpty)
        t.artKey = "sys:\(t.bundle)|\(t.title)|\(t.artist)"
        var art: NSImage?
        if !empty, t.artKey != lastArtTitle, let b64 = info["artworkData"] as? String, let data = Data(base64Encoded: b64) {
            art = NSImage(data: data); if art != nil { lastArtTitle = t.artKey }
        }
        DispatchQueue.main.async { [self] in
            if let art { onArtwork?(t.artKey, art) }
            track = empty ? nil : t
            onChange?()
        }
    }

    /// Jumps to a time (seconds) in whatever macOS says is playing. The helper wants microseconds.
    func seek(_ seconds: Double) {
        guard let script, let framework else { return }
        let us = Int(max(0, seconds) * 1_000_000)
        queue.async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            p.arguments = [script.path, framework.path, "seek", String(us)]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try? p.run(); p.waitUntilExit()
        }
    }

    /// Plays / pauses / skips whatever macOS says is playing. `command` is MediaRemote's number: 0 play, 1 pause, 2 toggle, 4 next, 5 previous.
    func send(_ command: Int) {
        guard let script, let framework else { return }
        queue.async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            p.arguments = [script.path, framework.path, "send", String(command)]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try? p.run(); p.waitUntilExit()
        }
    }
}
