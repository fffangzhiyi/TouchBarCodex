import Foundation

final class CodexRateLimitLogReader {
    private let databaseURL: URL
    private let fileManager: FileManager

    init(
        databaseURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/logs_2.sqlite"),
        fileManager: FileManager = .default
    ) {
        self.databaseURL = databaseURL
        self.fileManager = fileManager
    }

    func latestSnapshot() -> QuotaSnapshot? {
        guard fileManager.fileExists(atPath: databaseURL.path) else {
            return nil
        }

        let query = """
        SELECT ts, feedback_log_body
        FROM logs
        WHERE instr(feedback_log_body, 'websocket event: {"type":"codex.rate_limits"') > 0
        ORDER BY ts DESC
        LIMIT 50;
        """

        guard let output = runSQLiteJSON(query: query),
              let data = output.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }

        for row in rows {
            guard let timestamp = row["ts"] as? TimeInterval,
                  let body = row["feedback_log_body"] as? String,
                  let snapshot = QuotaParser.snapshot(
                      fromCodexRateLimitLogBody: body,
                      capturedAt: Date(timeIntervalSince1970: timestamp)
                  ) else {
                continue
            }

            return snapshot
        }

        return nil
    }

    private func runSQLiteJSON(query: String) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = ["-json", databaseURL.path, query]
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }
}
