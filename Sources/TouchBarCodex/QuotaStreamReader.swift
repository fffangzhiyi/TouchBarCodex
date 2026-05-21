import Darwin
import Foundation

final class QuotaStreamReader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TouchBarCodex.QuotaStreamReader")
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: CInt = -1
    private var offset: UInt64 = 0
    private var pendingPartialLine = ""
    private(set) var lastValidSnapshotAt: Date?

    var onSnapshot: ((QuotaSnapshot) -> Void)?
    var onUnavailable: (() -> Void)?

    deinit {
        stop()
    }

    func start(filePath: String) {
        stop()

        fileDescriptor = open(filePath, O_EVTONLY)
        guard fileDescriptor >= 0 else {
            onUnavailable?()
            return
        }

        offset = fileSize(atPath: filePath)
        readTailSnapshot(filePath: filePath)

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .extend, .delete, .rename],
            queue: queue
        )

        source.setEventHandler { [weak self] in
            self?.handleFileEvent(filePath: filePath)
        }

        let descriptorToClose = fileDescriptor
        source.setCancelHandler {
            if descriptorToClose >= 0 {
                close(descriptorToClose)
            }
        }

        self.source = source
        source.resume()
    }

    func stop() {
        source?.cancel()
        source = nil
        fileDescriptor = -1
        offset = 0
        pendingPartialLine = ""
    }

    func rereadTail(filePath: String) {
        queue.async { [weak self] in
            self?.readTailSnapshot(filePath: filePath)
        }
    }

    private func handleFileEvent(filePath: String) {
        let event = source?.data ?? []
        if event.contains(.delete) || event.contains(.rename) {
            onUnavailable?()
            return
        }

        readAppendedContent(filePath: filePath)
    }

    private func readAppendedContent(filePath: String) {
        guard let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: filePath)) else {
            onUnavailable?()
            return
        }

        defer {
            try? handle.close()
        }

        do {
            try handle.seek(toOffset: offset)
            let data = try handle.readToEnd() ?? Data()
            offset += UInt64(data.count)

            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                return
            }

            parseIncremental(text)
        } catch {
            onUnavailable?()
        }
    }

    private func parseIncremental(_ text: String) {
        let combined = pendingPartialLine + text
        let endsWithNewline = combined.hasSuffix("\n")
        var lines = combined.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        if !endsWithNewline {
            pendingPartialLine = lines.popLast() ?? ""
        } else {
            pendingPartialLine = ""
        }

        for line in lines where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let snapshot = QuotaParser.snapshot(fromLine: line) else {
                continue
            }

            lastValidSnapshotAt = Date()
            onSnapshot?(snapshot)
        }
    }

    private func readTailSnapshot(filePath: String) {
        guard let data = tailData(filePath: filePath, maxBytes: 256 * 1_024),
              let text = String(data: data, encoding: .utf8) else {
            onUnavailable?()
            return
        }

        offset = fileSize(atPath: filePath)

        if let snapshot = QuotaParser.latestSnapshot(in: tailText(text, maxLines: 300)) {
            lastValidSnapshotAt = Date()
            onSnapshot?(snapshot)
        }
    }

    private func tailText(_ text: String, maxLines: Int) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.suffix(maxLines).joined(separator: "\n")
    }

    private func tailData(filePath: String, maxBytes: UInt64) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: filePath)) else {
            return nil
        }

        defer {
            try? handle.close()
        }

        do {
            let size = try handle.seekToEnd()
            let startOffset = size > maxBytes ? size - maxBytes : 0
            try handle.seek(toOffset: startOffset)
            return try handle.readToEnd()
        } catch {
            return nil
        }
    }

    private func fileSize(atPath path: String) -> UInt64 {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? NSNumber else {
            return 0
        }

        return size.uint64Value
    }
}
