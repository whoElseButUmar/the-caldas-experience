import AppKit

@MainActor
final class Updates: NSObject {
    private let defaults = UserDefaults.standard
    private let preference = "installUpdatesAutomatically"
    private let lastCheck = "lastAutomaticUpdateCheck"
    private var automatic: Bool { defaults.bool(forKey: preference) }
    private var timer: Timer?
    private var progress: String?
    private var connection: NSXPCConnection?

    func add(to menu: NSMenu) {
        guard Bundle.main.bundleIdentifier == "io.github.whoelsebutumar.caldas" else { return }
        menu.addItem(withTitle: "Check for Updates…", action: #selector(manual), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Install Updates Automatically", action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(.separator())
        refresh(menu)
        schedule()
    }

    func refresh(_ menu: NSMenu) {
        for item in menu.items {
            if item.action == #selector(manual) {
                item.title = progress ?? "Check for Updates…"
                item.isEnabled = progress == nil
            } else if item.action == #selector(toggle) {
                item.state = automatic ? .on : .off
                item.isEnabled = progress == nil
            }
        }
    }

    @objc private func toggle() {
        guard progress == nil else { return }
        defaults.set(!automatic, forKey: preference)
        defaults.removeObject(forKey: lastCheck)
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        guard automatic else { return }
        let elapsed = Date().timeIntervalSince1970 - defaults.double(forKey: lastCheck)
        let delay = elapsed < 0 ? 0 : max(0, 86400 - elapsed)
        timer = .scheduledTimer(timeInterval: delay, target: self, selector: #selector(daily), userInfo: nil, repeats: false)
    }

    @objc private func daily() {
        guard automatic else { return }
        defaults.set(Date().timeIntervalSince1970, forKey: lastCheck)
        schedule()
        if progress == nil { request(automatic: true) }
    }

    @objc private func manual() {
        if progress == nil { request(automatic: false) }
    }

    private func request(automatic: Bool, install: String? = nil) {
        progress = install == nil ? "Checking for Updates…" : "Installing Update…"
        let client = NSXPCConnection(serviceName: "io.github.whoelsebutumar.caldas.updater")
        connection = client
        client.remoteObjectInterface = NSXPCInterface(with: CaldasUpdating.self)
        let finish: (String?, String?) -> Void = { [weak self, weak client] version, error in
            DispatchQueue.main.async {
                guard let self, let client, self.connection === client else { return }
                client.invalidate()
                self.connection = nil
                self.progress = nil
                if let error {
                    if !automatic || install != nil {
                        self.alert(install == nil ? "Couldn’t check for updates" : "Couldn’t install the update", error)
                    }
                } else if install != nil {
                    NSApp.terminate(nil)
                } else if let version {
                    if automatic || self.alert("Version \(version) is available",
                        "The Caldas Experience will download the update from GitHub, replace this copy and restart.",
                        confirm: true) {
                        self.request(automatic: automatic, install: version)
                    }
                } else if !automatic {
                    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                    self.alert("You’re up to date", "You’re running The Caldas Experience \(current).")
                }
            }
        }
        let failed = { finish(nil, "The update service stopped. Reopen the app and try again.") }
        client.interruptionHandler = failed
        client.invalidationHandler = failed
        client.resume()
        guard let proxy = client.remoteObjectProxyWithErrorHandler({ _ in failed() }) as? CaldasUpdating else {
            return failed()
        }
        proxy.request(install, reply: finish)
    }

    @discardableResult
    private func alert(_ title: String, _ detail: String, confirm: Bool = false) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: confirm ? "Install and Restart" : "OK")
        if confirm { alert.addButton(withTitle: "Later").keyEquivalent = "\u{1b}" }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
