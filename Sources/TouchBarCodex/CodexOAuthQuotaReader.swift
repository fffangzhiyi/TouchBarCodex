import Foundation

final class CodexOAuthQuotaReader: @unchecked Sendable {
    private let authURL: URL
    private let usageURL = "https://chatgpt.com/backend-api/wham/usage"
    private let session: URLSession
    private let fileManager: FileManager

    init(
        authURL: URL? = nil,
        fileManager: FileManager = .default,
        timeout: TimeInterval = 5
    ) {
        self.authURL = authURL ?? fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/auth.json")
        self.fileManager = fileManager
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: config)
    }

    func fetchSnapshot() async -> QuotaSnapshot? {
        guard let accessToken = readAccessToken() else {
            return nil
        }

        guard let url = URL(string: usageURL) else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.httpMethod = "GET"

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return nil
            }
            return QuotaParser.snapshot(fromOAuthResponse: data)
        } catch {
            return nil
        }
    }

    private func readAccessToken() -> String? {
        guard fileManager.fileExists(atPath: authURL.path),
              let data = try? Data(contentsOf: authURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = json["tokens"] as? [String: Any] else {
            return nil
        }

        if let accessToken = tokens["access_token"] as? String {
            return accessToken
        }

        return nil
    }
}
