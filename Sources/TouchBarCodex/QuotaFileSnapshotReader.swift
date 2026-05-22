import Foundation

enum QuotaFileSnapshotReader {
    private static let defaultChunkSize = 512 * 1_024
    private static let defaultMaxBytes = 32 * 1_024 * 1_024

    static func latestSnapshot(
        filePath: String,
        chunkSize: Int = defaultChunkSize,
        maxBytes: Int = defaultMaxBytes
    ) -> QuotaSnapshot? {
        return scanTail(filePath: filePath, chunkSize: chunkSize, maxBytes: maxBytes) { line in
            QuotaParser.snapshot(fromLine: line)
        }
    }

    static func latestContextSnapshot(
        filePath: String,
        chunkSize: Int = defaultChunkSize,
        maxBytes: Int = defaultMaxBytes
    ) -> QuotaSnapshot? {
        return scanTail(filePath: filePath, chunkSize: chunkSize, maxBytes: maxBytes) { line in
            QuotaParser.contextSnapshot(fromLine: line)
        }
    }

    private static func scanTail(
        filePath: String,
        chunkSize: Int,
        maxBytes: Int,
        parser: (String) -> QuotaSnapshot?
    ) -> QuotaSnapshot? {
        guard chunkSize > 0,
              maxBytes > 0,
              let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: filePath)) else {
            return nil
        }

        defer {
            try? handle.close()
        }

        do {
            let fileSize = try handle.seekToEnd()
            var endOffset = fileSize
            var scannedBytes: UInt64 = 0
            var buffer = Data()

            while endOffset > 0 && scannedBytes < UInt64(maxBytes) {
                let remainingLimit = UInt64(maxBytes) - scannedBytes
                let readSize = min(UInt64(chunkSize), endOffset, remainingLimit)
                let startOffset = endOffset - readSize

                try handle.seek(toOffset: startOffset)
                let chunk = try handle.read(upToCount: Int(readSize)) ?? Data()
                buffer = chunk + buffer

                if let snapshot = snapshot(in: buffer, startsAtBeginning: startOffset == 0, parser: parser) {
                    return snapshot
                }

                scannedBytes += readSize
                endOffset = startOffset
            }
        } catch {
            return nil
        }

        return nil
    }

    private static func snapshot(in data: Data, startsAtBeginning: Bool, parser: (String) -> QuotaSnapshot?) -> QuotaSnapshot? {
        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        if !startsAtBeginning && !lines.isEmpty {
            lines.removeFirst()
        }

        for line in lines.reversed() where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let snapshot = parser(line) {
                return snapshot
            }
        }

        return nil
    }
}