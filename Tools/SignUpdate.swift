import CryptoKit
import Foundation

@main
struct SignUpdate {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw UpdateFailure.release }
        let archive = URL(fileURLWithPath: CommandLine.arguments[1])
        let keyURL = URL.applicationSupportDirectory.appending(path: "Caldas Release Signing/update.key")
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyURL))
        guard key.publicKey.rawRepresentation.base64EncodedString() == releaseKey else {
            throw UpdateFailure.invalid
        }
        let payload = try Data(contentsOf: archive)
        let signature = try key.signature(for: payload)
        try Release.verify(payload, signature: signature)
        try signature.write(to: archive.appendingPathExtension("sig"), options: .atomic)
    }
}
