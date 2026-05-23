import Foundation

final class CodexSessionMonitor: @unchecked Sendable {
    private let databaseURL: URL
    private let fileManager: FileManager
    private var pollTimer: Timer?
    private var lastDetectedThreadId: String?

    var onThreadChanged: ((String) -> Void)?

    init(
        databaseURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/logs_2.sqlite"),
        fileManager: FileManager = .default
    ) {
        self.databaseURL = databaseURL
        self.fileManager = fileManager
    }

    func start(pollInterval: TimeInterval = 1.0) {
        stop()
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.checkForThreadChange()
        }
        checkForThreadChange()
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func checkForThreadChange() {
        guard let threadId = latestResumedThreadId(),
              threadId != lastDetectedThreadId else {
            return
        }

        lastDetectedThreadId = threadId
        let callback = onThreadChanged
        DispatchQueue.main.async {
            callback?(threadId)
        }
    }

    private func latestResumedThreadId() -> String? {
        guard fileManager.fileExists(atPath: databaseURL.path) else {
            return nil
        }

        let query = """
        SELECT feedback_log_body
        FROM logs
        WHERE feedback_log_body LIKE '%rpc.method=\"thread/resume\"%'
          AND feedback_log_body LIKE '%shell_snapshot{thread_id=%'
        ORDER BY id DESC
        LIMIT 1;
        """

        guard let output = runSQLite(query: query) else {
            return nil
        }

        return extractThreadId(from: output)
    }

    private func extractThreadId(from logBody: String) -> String? {
        let pattern = #"thread_id=([a-zA-Z0-9-]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let range = NSRange(logBody.startIndex..<logBody.endIndex, in: logBody)
        guard let match = regex.firstMatch(in: logBody, range: range),
              let captureRange = Range(match.range(at: 1), in: logBody) else {
            return nil
        }

        return String(logBody[captureRange])
    }

    private func runSQLite(query: String) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [databaseURL.path, query]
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
