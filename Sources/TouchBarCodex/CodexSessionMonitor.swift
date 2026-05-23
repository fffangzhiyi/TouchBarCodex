import Foundation

final class CodexSessionMonitor: @unchecked Sendable {
    struct ThreadEvent: Equatable {
        let id: Int64
        let timestampMilliseconds: Int64
        let threadId: String
    }

    private let databaseURL: URL
    private let fileManager: FileManager
    private var pollTimer: Timer?
    private var lastDetectedEventId: Int64?

    var onThreadChanged: ((ThreadEvent) -> Void)?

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
        lastDetectedEventId = latestResumedThreadEvent()?.id
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.checkForThreadChange()
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func checkForThreadChange() {
        guard let event = latestResumedThreadEvent(),
              event.id != lastDetectedEventId else {
            return
        }

        lastDetectedEventId = event.id
        let callback = onThreadChanged
        DispatchQueue.main.async {
            callback?(event)
        }
    }

    func latestResumedThreadEvent() -> ThreadEvent? {
        guard fileManager.fileExists(atPath: databaseURL.path) else {
            return nil
        }

        let query = """
        SELECT id, ts, ts_nanos, thread_id, feedback_log_body
        FROM logs
        WHERE feedback_log_body LIKE '%rpc.method=\"thread/resume\"%'
          AND (
            thread_id IS NOT NULL
            OR feedback_log_body LIKE '%shell_snapshot{thread_id=%'
        )
        ORDER BY id DESC
        LIMIT 1;
        """

        guard let output = runSQLiteJSON(query: query),
              let data = output.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let row = rows.first else {
            return nil
        }

        let threadId: String?
        if let value = row["thread_id"] as? String, !value.isEmpty {
            threadId = value
        } else if let body = row["feedback_log_body"] as? String {
            threadId = extractThreadId(from: body)
        } else {
            threadId = nil
        }

        guard let id = int64Value(row["id"]),
              let timestampSeconds = int64Value(row["ts"]),
              let resolvedThreadId = threadId else {
            return nil
        }

        let timestampNanos = int64Value(row["ts_nanos"]) ?? 0
        return ThreadEvent(
            id: id,
            timestampMilliseconds: timestampSeconds * 1_000 + timestampNanos / 1_000_000,
            threadId: resolvedThreadId
        )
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

    private func int64Value(_ value: Any?) -> Int64? {
        if let int = value as? Int {
            return Int64(int)
        }

        if let int64 = value as? Int64 {
            return int64
        }

        if let number = value as? NSNumber {
            return number.int64Value
        }

        return nil
    }
}
