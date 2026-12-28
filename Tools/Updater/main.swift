import AppKit

final class Service: NSObject, NSXPCListenerDelegate, CaldasUpdating {
    private let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard let caller = NSRunningApplication(processIdentifier: connection.processIdentifier),
              caller.bundleURL?.path == app.path,
              caller.bundleIdentifier == "io.github.whoelsebutumar.caldas" else { return false }
        connection.exportedInterface = NSXPCInterface(with: CaldasUpdating.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func request(_ installVersion: String?, reply: @escaping (String?, String?) -> Void) {
        guard let pid = NSXPCConnection.current()?.processIdentifier else {
            return reply(nil, UpdateFailure.changed.rawValue)
        }
        Task {
            do {
                let current = try Installer.version(at: app)
                let github = GitHub()
                guard let version = try await github.latest(after: current) else {
                    if installVersion != nil { throw UpdateFailure.changed }
                    return reply(nil, nil)
                }
                guard let installVersion else { return reply(version.text, nil) }
                guard version.text == installVersion else { throw UpdateFailure.release }
                let installer = Installer(app: app, current: current)
                try installer.checkLocation()
                let archive = try await github.download(version)
                try await installer.install(archive, version: version) { url in
                    let config = NSWorkspace.OpenConfiguration()
                    config.createsNewApplicationInstance = true
                    config.arguments = ["--caldas-update"]
                    config.activates = false
                    let running = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
                    guard let running, running.processIdentifier != pid else { return false }
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    return !running.isTerminated
                }
                reply(version.text, nil)
            } catch let failure as UpdateFailure {
                reply(nil, failure.rawValue)
            } catch is URLError {
                reply(nil, UpdateFailure.network.rawValue)
            } catch {
                reply(nil, UpdateFailure.install.rawValue)
            }
        }
    }
}

let service = Service()
let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
