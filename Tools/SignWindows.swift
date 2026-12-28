import CryptoKit
import Foundation

// Sign only the two tested portable archives. The private key stays on the release Mac.
@main
struct SignWindows {
    static let trusted = "hLd3sHWAF54jwm7rsv7oLHJEWsxbBIbH3QSbn4ZS/IdXIJwJx31cdIcO0X1cDskYjiaT7O7xg6e1U+zCAfTsXQ=="

    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4, args[1].wholeMatch(of: /[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}/) != nil else {
            fatalError("Pass a stable version, the directory with both ZIPs and the output file.")
        }
        let keyURL = URL.applicationSupportDirectory.appending(path: "Caldas Release Signing/windows-p256.key")
        let key = try P256.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyURL))
        precondition(key.publicKey.x963Representation.dropFirst().base64EncodedString() == trusted)
        var fields = ["caldas-windows-v1", args[1]]
        for arch in ["x64", "arm64"] {
            let file = URL(fileURLWithPath: args[2]).appendingPathComponent("The-Caldas-Experience-\(arch).zip")
            let payload = try Data(contentsOf: file)
            precondition(payload.count > 0 && payload.count <= 64 * 1024 * 1024)
            fields.append(SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined())
        }
        let record = fields.joined(separator: " ")
        let signature = try key.signature(for: Data(record.utf8))
        precondition(key.publicKey.isValidSignature(signature, for: Data(record.utf8)))
        let feed = record + " " + signature.rawRepresentation.base64EncodedString() + "\n"
        try feed.write(toFile: args[3], atomically: true, encoding: .utf8)
    }
}
