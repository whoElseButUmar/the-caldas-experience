import AppKit

struct Installer {
    static let name = "The Caldas Experience"
    let app: URL
    let current: Version
    private let fm = FileManager.default

    static func version(at url: URL) throws -> Version {
        let plist = url.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "io.github.whoelsebutumar.caldas",
              info["CFBundleExecutable"] as? String == name,
              let text = info["CFBundleShortVersionString"] as? String, let version = Version(text)
        else { throw UpdateFailure.invalid }
        guard let minimum = info["LSMinimumSystemVersion"] as? String,
           let required = Version(minimum.components(separatedBy: ".").count == 2 ? minimum + ".0" : minimum)
        else { throw UpdateFailure.invalid }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        guard let system = Version("\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"),
              system >= required else { throw UpdateFailure.incompatible }
        return version
    }

    func checkLocation() throws {
        let folder = app.deletingLastPathComponent()
        let accepted = ["/Applications", fm.homeDirectoryForCurrentUser.appending(path: "Applications").path]
        guard app.lastPathComponent == Self.name + ".app", accepted.contains(folder.path),
              app.resolvingSymlinksInPath().path == app.path,
              fm.isWritableFile(atPath: folder.path), fm.isWritableFile(atPath: app.path)
        else { throw UpdateFailure.location }
        guard try Self.version(at: app) == current else { throw UpdateFailure.changed }
    }

    private func run(_ command: String, _ arguments: [String]) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: command)
        task.arguments = arguments
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw UpdateFailure.invalid }
    }

    func install(_ archive: Data, version: Version, launch: (URL) async -> Bool) async throws {
        guard version > current else { throw UpdateFailure.changed }
        try checkLocation()
        let stage = app.deletingLastPathComponent().appending(path: ".caldas-\(UUID().uuidString).noindex")
        try fm.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var clean = true
        defer { if clean { try? fm.removeItem(at: stage) } }
        let zip = stage.appending(path: "update.zip")
        try archive.write(to: zip, options: .withoutOverwriting)
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, stage.path])
        let replacement = stage.appending(path: app.lastPathComponent)
        guard replacement.resolvingSymlinksInPath().path == replacement.path,
              try Self.version(at: replacement) == version else { throw UpdateFailure.invalid }
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", "--all-architectures", replacement.path])
        try checkLocation()
        try await Self.swap(app, replacement, launch: launch, keepBackup: { clean = false })
    }

    static func swap(_ app: URL, _ replacement: URL, launch: (URL) async -> Bool, keepBackup: () -> Void) async throws {
        guard renamex_np(app.path, replacement.path, UInt32(RENAME_SWAP)) == 0 else { throw UpdateFailure.install }
        if !(await launch(app)) {
            if renamex_np(app.path, replacement.path, UInt32(RENAME_SWAP)) != 0 {
                keepBackup()
                throw UpdateFailure.changed
            }
            throw UpdateFailure.install
        }
    }
}
