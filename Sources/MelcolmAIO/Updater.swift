import AppKit

/// Update checker: reads site/latest.json, and if a newer build exists offers to open the download page.
/// It never installs anything by itself (the download is a normal file you open yourself).
final class Updater {
    static let shared = Updater()
    private var timer: Timer?

    /// Settings ▸ General ▸ About ▸ "Check for updates automatically".
    static var auto: Bool {
        get { LaunchConfig.store.object(forKey: "autoUpdateCheck") as? Bool ?? true }
        set { LaunchConfig.store.set(newValue, forKey: "autoUpdateCheck") }
    }

    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in if Updater.auto { self?.check(manual: false) } }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            if Updater.auto { self?.check(manual: false) }
        }
    }

    func check(manual: Bool) {
        var req = URLRequest(url: LaunchConfig.feedURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 15
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { self?.handle(j, manual: manual) }
        }.resume()
    }

    private func handle(_ j: [String: Any]?, manual: Bool) {
        guard let j, let build = j["build"] as? Int, let version = j["version"] as? String,
              let link = j["url"] as? String, let url = URL(string: link), url.scheme == "https" else {
            if manual { say("Could not check for updates", "Check your internet and try again.") }
            return
        }
        let mine = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
        guard build > mine else {
            if manual { say("You're up to date", "You have the newest version.") }
            return
        }
        if !manual, LaunchConfig.store.integer(forKey: "skippedBuild") == build { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Version \(version) is available"
        alert.informativeText = (j["notes"] as? String) ?? "A newer version is ready to download."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Skip this version")
        switch alert.runModal() {
        case .alertFirstButtonReturn: NSWorkspace.shared.open(url)
        case .alertThirdButtonReturn: LaunchConfig.store.set(build, forKey: "skippedBuild")
        default: break
        }
    }

    private func say(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
