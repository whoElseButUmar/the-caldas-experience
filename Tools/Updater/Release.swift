import CryptoKit
import Foundation

let releaseKey = "ZVqBTS+H+bhl/NuayWoexL0Ptvj3tnyA+dybt0Lvbus="

enum UpdateFailure: String, LocalizedError {
    case network = "Couldn’t reach GitHub. Check your connection and try again later."
    case release = "GitHub didn’t return a complete stable release. Try again later."
    case invalid = "The download didn’t pass verification. Your app hasn’t changed."
    case location = "Open The Caldas Experience from a writable Applications folder and try again."
    case changed = "The installed app changed. Reopen it from Applications and try again."
    case install = "Check that you have space and permission to update the app in Applications."
    case incompatible = "This update requires a newer version of macOS."

    var errorDescription: String? { rawValue }
}

struct Version: Comparable {
    let text: String
    private let numbers: [Int]

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ (1...6).contains($0.count) }),
              parts.allSatisfy({ part in Int(part).map { $0 >= 0 && String($0) == part } == true })
        else { return nil }
        self.text = text
        numbers = parts.compactMap { Int($0) }
    }

    static func < (lhs: Version, rhs: Version) -> Bool {
        lhs.numbers.lexicographicallyPrecedes(rhs.numbers)
    }

    var filename: String { "The-Caldas-Experience-\(text)-universal.zip" }
}

struct Release: Decodable {
    struct Asset: Decodable { let name: String }
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    func available(after current: Version) throws -> Version? {
        guard !draft, !prerelease, tag_name.first == "v",
              let version = Version(String(tag_name.dropFirst())) else { throw UpdateFailure.release }
        guard version > current else { return nil }
        let names = Set(assets.map(\.name))
        guard names.contains(version.filename), names.contains(version.filename + ".sig")
        else { throw UpdateFailure.release }
        return version
    }

    static func verify(_ data: Data, signature: Data, publicKey: String = releaseKey) throws {
        guard let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(signature, for: data) else { throw UpdateFailure.invalid }
    }
}
