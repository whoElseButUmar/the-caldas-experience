import Foundation

final class GitHub: NSObject, URLSessionTaskDelegate {
    private let repo = "whoElseButUmar/the-caldas-experience"

    func latest(after current: Version) async throws -> Version? {
        let data = try await fetch("https://api.github.com/repos/\(repo)/releases/latest", limit: 1_048_576)
        guard let release = try? JSONDecoder().decode(Release.self, from: data) else { throw UpdateFailure.release }
        return try release.available(after: current)
    }

    func download(_ version: Version) async throws -> Data {
        let url = "https://github.com/\(repo)/releases/download/v\(version.text)/\(version.filename)"
        let signature = try await fetch(url + ".sig", limit: 64)
        let archive = try await fetch(url, limit: 32 * 1024 * 1024)
        try Release.verify(archive, signature: signature)
        return archive
    }

    private func fetch(_ address: String, limit: Int) async throws -> Data {
        guard let url = URL(string: address) else { throw UpdateFailure.release }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("The-Caldas-Experience", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength <= limit else { throw UpdateFailure.release }
        var result = Data()
        for try await byte in bytes {
            guard result.count < limit else { throw UpdateFailure.release }
            result.append(byte)
        }
        return result
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        let hosts = ["github.com", "api.github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com"]
        guard let url = request.url, url.scheme == "https", hosts.contains(url.host ?? ""),
              url.port == nil || url.port == 443 else { return completionHandler(nil) }
        completionHandler(request)
    }
}
