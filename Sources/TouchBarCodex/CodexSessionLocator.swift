import Foundation

struct CodexSession: Equatable {
    let threadId: String
    let rolloutFilePath: String
    let updatedAtMilliseconds: Int64
}

final class CodexSessionLocator {
    private let codexDirectory: URL
    private let fileManager: FileManager

    init(
        codexDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex"),
        fileManager: FileManager = .default
    ) {
        self.codexDirectory = codexDirectory
        self.fileManager = fileManager
    }

    func locateActiveSession() -> CodexSession? {
        if let session = locateFromStateDatabase() {
            return session
        }

        return locateMostRecentlyModifiedRollout()
    }

    private func locateFromStateDatabase() -> CodexSession? {
        let databaseURL = codexDirectory.appendingPathComponent("state_5.sqlite")
        guard fileManager.fileExists(atPath: databaseURL.path) else {
            return nil
        }

        let query = "SELECT id, rollout_path, updated_at_ms FROM threads ORDER BY updated_at_ms DESC LIMIT 1;"
        guard let output = runSQLite(databaseURL: databaseURL, query: query) else {
            return nil
        }

        let parts = output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 3,
              let updatedAt = Int64(parts[2]) else {
            return nil
        }

        let threadId = String(parts[0])
        let rolloutPath = String(parts[1])
        let resolvedPath = rolloutPath.hasPrefix("/")
            ? rolloutPath
            : codexDirectory.appendingPathComponent(rolloutPath).path

        guard fileManager.fileExists(atPath: resolvedPath) else {
            return nil
        }

        return CodexSession(
            threadId: threadId,
            rolloutFilePath: resolvedPath,
            updatedAtMilliseconds: updatedAt
        )
    }

    private func runSQLite(databaseURL: URL, query: String) -> String? {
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

    private func locateMostRecentlyModifiedRollout() -> CodexSession? {
        let sessionsURL = codexDirectory.appendingPathComponent("sessions")
        guard let enumerator = fileManager.enumerator(
            at: sessionsURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var newest: (url: URL, modifiedAt: Date)?

        for case let fileURL as URL in enumerator where fileURL.lastPathComponent.hasPrefix("rollout-") && fileURL.pathExtension == "jsonl" {
            let modifiedAt = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast

            if newest == nil || modifiedAt > newest!.modifiedAt {
                newest = (fileURL, modifiedAt)
            }
        }

        guard let newest else {
            return nil
        }

        return CodexSession(
            threadId: threadId(fromRolloutFilename: newest.url.lastPathComponent) ?? newest.url.deletingPathExtension().lastPathComponent,
            rolloutFilePath: newest.url.path,
            updatedAtMilliseconds: Int64(newest.modifiedAt.timeIntervalSince1970 * 1_000)
        )
    }

    func locate(byThreadId threadId: String) -> CodexSession? {
        let databaseURL = codexDirectory.appendingPathComponent("state_5.sqlite")
        guard fileManager.fileExists(atPath: databaseURL.path) else {
            return nil
        }

        let query = "SELECT rollout_path, updated_at_ms FROM threads WHERE id = '\(threadId)';"
        guard let output = runSQLite(databaseURL: databaseURL, query: query) else {
            return nil
        }

        let parts = output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 2,
              let updatedAt = Int64(parts[1]) else {
            return nil
        }

        let rolloutPath = String(parts[0])
        let resolvedPath = rolloutPath.hasPrefix("/")
            ? rolloutPath
            : codexDirectory.appendingPathComponent(rolloutPath).path

        guard fileManager.fileExists(atPath: resolvedPath) else {
            return nil
        }

        return CodexSession(
            threadId: threadId,
            rolloutFilePath: resolvedPath,
            updatedAtMilliseconds: updatedAt
        )
    }

    private func threadId(fromRolloutFilename filename: String) -> String? {
        let prefix = "rollout-"
        let suffix = ".jsonl"
        guard filename.hasPrefix(prefix), filename.hasSuffix(suffix) else {
            return nil
        }

        let body = filename.dropFirst(prefix.count).dropLast(suffix.count)
        guard let range = body.range(of: "-019", options: .backwards) else {
            return nil
        }

        return String(body[range.lowerBound...].dropFirst())
    }
}
