import Foundation
import Testing
@testable import TouchBarCodex

@Test @MainActor func startSeedsExistingResumeWithoutCallingHandler() async throws {
    let databaseURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
    defer {
        try? FileManager.default.removeItem(at: databaseURL)
    }

    try runSQLite(
        databaseURL: databaseURL,
        sql: """
        \(createLogsTableSQL)
        \(insertResumeSQL(timestamp: 1_779_508_811, threadId: "old-resumed-thread"))
        """
    )

    let monitor = CodexSessionMonitor(databaseURL: databaseURL)
    var observedThreadId: String?
    monitor.onThreadChanged = { event in
        observedThreadId = event.threadId
    }

    monitor.start(pollInterval: 60)
    defer {
        monitor.stop()
    }

    try await Task.sleep(for: .milliseconds(100))

    #expect(observedThreadId == nil)
}

@Test @MainActor func emitsNewResumeAfterStartEvenWhenThreadIdMatchesSeed() async throws {
    let databaseURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("sqlite")
    defer {
        try? FileManager.default.removeItem(at: databaseURL)
    }

    try runSQLite(
        databaseURL: databaseURL,
        sql: """
        \(createLogsTableSQL)
        \(insertResumeSQL(timestamp: 1_779_508_811, threadId: "same-thread"))
        """
    )

    let monitor = CodexSessionMonitor(databaseURL: databaseURL)
    var observedAfterSeed: String?
    var shouldRecord = false
    monitor.onThreadChanged = { event in
        guard shouldRecord else {
            return
        }
        observedAfterSeed = event.threadId
    }

    monitor.start(pollInterval: 0.05)
    defer {
        monitor.stop()
    }

    try await Task.sleep(for: .milliseconds(100))
    shouldRecord = true

    try runSQLite(
        databaseURL: databaseURL,
        sql: insertResumeSQL(timestamp: 1_779_508_900, threadId: "same-thread")
    )
    try await Task.sleep(for: .milliseconds(150))

    #expect(observedAfterSeed == "same-thread")
}

private func runSQLite(databaseURL: URL, sql: String) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = [databaseURL.path, sql]
    process.standardOutput = Pipe()
    process.standardError = Pipe()

    try process.run()
    process.waitUntilExit()

    #expect(process.terminationStatus == 0)
}

private let createLogsTableSQL = """
CREATE TABLE logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ts INTEGER NOT NULL,
    ts_nanos INTEGER NOT NULL DEFAULT 0,
    level TEXT NOT NULL DEFAULT 'INFO',
    target TEXT NOT NULL DEFAULT 'log',
    feedback_log_body TEXT,
    module_path TEXT,
    file TEXT,
    line INTEGER,
    thread_id TEXT,
    process_uuid TEXT,
    estimated_bytes INTEGER NOT NULL DEFAULT 0
);
"""

private func insertResumeSQL(timestamp: Int, threadId: String) -> String {
    """
    INSERT INTO logs (ts, thread_id, feedback_log_body) VALUES (
        \(timestamp),
        '\(threadId)',
        'app_server.request{rpc.method="thread/resume"}:session_init:shell_snapshot{thread_id=\(threadId)}: ready'
    );
    """
}
