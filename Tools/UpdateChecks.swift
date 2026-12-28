import CryptoKit
import Foundation

@main
struct UpdateChecks {
    static func rejects(_ expected: UpdateFailure, _ body: () throws -> Void) throws {
        do {
            try body()
            fatalError("Expected \(expected)")
        } catch let failure as UpdateFailure { precondition(failure == expected) }
    }

    static func main() async throws {
        for text in ["1.0", "1.0.0-beta", "1.00.0", "1.-2.4", "2.1.0/../", "1.0.0\n", "1.+1.1"] {
            precondition(Version(text) == nil)
        }
        let old = Version("1.9.9")!
        let new = Version("1.10.0")!
        let files = [Release.Asset(name: new.filename), Release.Asset(name: new.filename + ".sig")]
        let stable = Release(tag_name: "v1.10.0", draft: false, prerelease: false, assets: files)
        let offer = try stable.available(after: old)
        let same = try stable.available(after: new)
        let older = try stable.available(after: Version("2.0.0")!)
        precondition(offer == new && same == nil && older == nil)
        for release in [
            Release(tag_name: "v1.10.0", draft: false, prerelease: true, assets: files),
            Release(tag_name: "v1.10.0", draft: true, prerelease: false, assets: files),
            Release(tag_name: "v1.10.0", draft: false, prerelease: false, assets: [files[0]]),
        ] {
            try rejects(.release) { _ = try release.available(after: old) }
        }

        let key = Curve25519.Signing.PrivateKey()
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        let data = Data("archive".utf8)
        let sig = try key.signature(for: data)
        try Release.verify(data, signature: sig, publicKey: publicKey)
        try rejects(.invalid) { try Release.verify(data + Data([0]), signature: sig, publicKey: publicKey) }
        try rejects(.invalid) { try Release.verify(data, signature: sig) }

        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appending(path: UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let app = folder.appending(path: "current")
        let staged = folder.appending(path: "replacement")
        try data.write(to: app)
        try sig.write(to: staged)
        try rejects(.location) { try Installer(app: app, current: old).checkLocation() }
        try rejects(.invalid) { _ = try Installer.version(at: staged) }
        do {
            try await Installer.swap(app, staged, launch: { _ in false }, keepBackup: { fatalError() })
            fatalError("Expected rollback")
        } catch UpdateFailure.install {}
        let before = try Data(contentsOf: app)
        precondition(before == data)
        try await Installer.swap(app, staged, launch: { _ in true }, keepBackup: { fatalError() })
        let after = try Data(contentsOf: app)
        precondition(after == sig)
        print("Passed update version, asset, signature, location, swap and rollback checks")
    }
}
