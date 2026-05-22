import Foundation

enum QuotaFileSnapshotReader {
    private static let defaultChunkSize = 512 * 1_024
    private static let defaultMaxBytes = 32 * 1_024 * 1_024

    static func latestSnapshot(
        filePath: String,
        chunkSize: Int = defaultChunkSize,
        maxBytes: Int = defaultMaxBytes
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

                if let snapshot = latestSnapshot(in: buffer, startsAtBeginning: startOffset == 0) {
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

    private static func latestSnapshot(in data: Data, startsAtBeginning: Bool) -> QuotaSnapshot? {
        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        if !startsAtBeginning && !lines.isEmpty {
            lines.removeFirst()
        }

        for line in lines.reversed() where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let snapshot = QuotaParser.snapshot(fromLine: line) {
                return snapshot
            }
        }

        return nil
    }
}
