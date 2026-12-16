import AppKit
import SwiftUI

/// Everything you change before selling lives here (or is filled in for you by scripts/set-config.sh).
enum LaunchConfig {
    /// Days of free use before the bar asks for a license.
    static let trialDays = 14
    /// false = the app never blocks anything (handy while testing); true = the bar asks for a license when the trial ends.
    static let enforce = true
    /// A licensed Mac that cannot reach the license server keeps working for this many days.
    static let offlineGraceDays = 7
    /// Where the Buy button goes.
    static let buyURL = URL(string: "https://REPLACE-DOMAIN/#pricing")!
    /// The file that says which version is newest (see site/latest.json).
    static let feedURL = URL(string: "https://REPLACE-DOMAIN/latest.json")!
    /// Lemon Squeezy's public License API (no secret key needed in the app).
    static let licenseAPI = "https://api.lemonsqueezy.com/v1/licenses"
    /// License and update choices live apart from the app's other settings, so "Reset all settings" never wipes a license.
    static let store = UserDefaults(suiteName: "com.melcolm.allinone.license") ?? .standard
}

/// The 14-day trial and the license key. Checks the key with the store when you activate, then again every few hours.
final class LicenseModel: ObservableObject {
    static let shared = LicenseModel()

    enum Status: Equatable { case trial(daysLeft: Int), licensed, expired }

    @Published private(set) var status: Status = .trial(daysLeft: LaunchConfig.trialDays)
    @Published var message = ""
    @Published var busy = false

    private var store: UserDefaults { LaunchConfig.store }
    private var key: String { store.string(forKey: "key") ?? "" }
    private var instance: String { store.string(forKey: "instance") ?? "" }
    private var timer: Timer?

    /// True when the trial is over and there is no valid license.
    var isBlocked: Bool { LaunchConfig.enforce && status == .expired }

    var summary: String {
        switch status {
        case .licensed: return "Licensed. Thank you!"
        case .trial(let d): return "Free trial: \(d) day\(d == 1 ? "" : "s") left"
        case .expired: return "Your free trial has ended"
        }
    }

    func start() {
        refresh()
        if !key.isEmpty { validate() }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.refresh()
            if self?.key.isEmpty == false { self?.validate() }
        }
        // Give the bar a moment to appear, then show the license window once if the trial has ended.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.isBlocked == true { LicenseWindow.show() }
        }
    }

    /// Works out the status from what is stored on this Mac (no internet needed).
    func refresh() {
        if !key.isEmpty {
            let lastOK = store.object(forKey: "lastOK") as? Date ?? .distantPast
            let ageDays = Date().timeIntervalSince(lastOK) / 86400
            status = ageDays < Double(LaunchConfig.offlineGraceDays) ? .licensed : .expired
            return
        }
        let elapsed = Date().timeIntervalSince(trialStart) / 86400
        let left = Int(ceil(Double(LaunchConfig.trialDays) - elapsed))
        status = left > 0 ? .trial(daysLeft: left) : .expired
    }

    // MARK: Trial start (kept in two places so a settings reset does not restart it)

    private static var trialFile: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MelcolmAIO/trial.txt")
    }

    private var trialStart: Date {
        let saved = store.object(forKey: "trialStart") as? Date
        let file = (try? String(contentsOf: Self.trialFile, encoding: .utf8))
            .flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .map { Date(timeIntervalSince1970: $0) }
        let found = [saved, file].compactMap { $0 }.min() ?? Date()
        if saved == nil { store.set(found, forKey: "trialStart") }
        if file == nil {
            try? FileManager.default.createDirectory(at: Self.trialFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? String(found.timeIntervalSince1970).write(to: Self.trialFile, atomically: true, encoding: .utf8)
        }
        return found
    }

    // MARK: Talking to the store

    private func post(_ path: String, _ fields: [String: String], done: @escaping ([String: Any]?) -> Void) {
        guard let url = URL(string: LaunchConfig.licenseAPI + "/" + path) else { done(nil); return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var comps = URLComponents()
        comps.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { done(obj) }
        }.resume()
    }

    /// Turns a pasted key into an active license on this Mac.
    func activate(_ raw: String) {
        let k = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { message = "Paste your license key first."; return }
        busy = true; message = "Checking your key…"
        let name = (Host.current().localizedName ?? "Mac").replacingOccurrences(of: "+", with: " ")
        post("activate", ["license_key": k, "instance_name": name]) { [weak self] j in
            guard let self else { return }
            self.busy = false
            guard let j else { self.message = "Could not reach the license server. Check your internet and try again."; return }
            if (j["activated"] as? Bool) == true, let inst = (j["instance"] as? [String: Any])?["id"] as? String {
                self.store.set(k, forKey: "key"); self.store.set(inst, forKey: "instance"); self.store.set(Date(), forKey: "lastOK")
                self.message = "Thank you! Your license is active."
                self.refresh()
            } else {
                self.message = (j["error"] as? String) ?? "That key did not work. Check it and try again."
            }
        }
    }

    /// Asks the store if this license is still good (a monthly plan that was cancelled stops here).
    func validate() {
        post("validate", ["license_key": key, "instance_id": instance]) { [weak self] j in
            guard let self, let j else { return }   // no internet: the offline grace period covers it
            if (j["valid"] as? Bool) == true {
                self.store.set(Date(), forKey: "lastOK")
            } else {
                self.store.removeObject(forKey: "key"); self.store.removeObject(forKey: "instance")
                self.message = (j["error"] as? String) ?? "This license is no longer active."
            }
            self.refresh()
            if self.isBlocked { LicenseWindow.show() }
        }
    }

    /// Frees this Mac's seat so the key can be used on another Mac.
    func deactivate() {
        let (k, i) = (key, instance)
        store.removeObject(forKey: "key"); store.removeObject(forKey: "instance"); store.removeObject(forKey: "lastOK")
        message = "This Mac is no longer using the license."
        refresh()
        if !k.isEmpty { post("deactivate", ["license_key": k, "instance_id": i]) { _ in } }
    }
}

struct LicenseView: View {
    @ObservedObject private var model = LicenseModel.shared
    @State private var entry = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Melcolm All-in-One Productivity").font(.system(size: 17, weight: .bold))
            Text(model.summary).font(.system(size: 13, weight: .semibold))
            if model.status == .licensed {
                Text("This Mac is activated. You can use the license on a few Macs; free this seat first if you want to move it.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Free this Mac's seat") { model.deactivate() }
                    Spacer()
                }
            } else {
                Text(model.status == .expired
                     ? "Pick a plan to keep using the bar: $2.99 per month, or $19 once. Already bought? Paste your key below."
                     : "Enjoying it? $2.99 per month, or $19 once. Already bought? Paste your key below.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                TextField("License key", text: $entry).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Activate") { model.activate(entry) }.disabled(model.busy)
                    Button("Buy a license") { NSWorkspace.shared.open(LaunchConfig.buyURL) }
                    Spacer()
                }
            }
            if !model.message.isEmpty {
                Text(model.message).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(width: 420, height: 270, alignment: .topLeading)
    }
}

enum LicenseWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 270), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "License"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: LicenseView())
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
