@preconcurrency import AppKit

@MainActor
final class SegmentedProgressView: NSView {
    private let segmentCount: Int
    private var fillFractions: [Double]
    private var fillColor: NSColor

    init(segmentCount: Int = 10) {
        self.segmentCount = segmentCount
        self.fillFractions = Array(repeating: 0, count: segmentCount)
        self.fillColor = .systemGray
        super.init(frame: NSRect(x: 0, y: 0, width: 74, height: 12))
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 74, height: 12)
    }

    func update(percent: Double, color: QuotaColor) {
        fillFractions = SegmentedProgress.fractions(for: percent, segments: segmentCount)
        fillColor = color.nsColor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let gap: CGFloat = 2
        let segmentWidth = (bounds.width - gap * CGFloat(segmentCount - 1)) / CGFloat(segmentCount)
        let segmentHeight = bounds.height
        let cornerRadius: CGFloat = 2.5

        for index in 0..<segmentCount {
            let x = CGFloat(index) * (segmentWidth + gap)
            let rect = NSRect(x: x, y: 0, width: segmentWidth, height: segmentHeight)
            let backgroundPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)

            NSColor(calibratedWhite: 0.32, alpha: 0.55).setFill()
            backgroundPath.fill()

            let fraction = CGFloat(fillFractions[index])
            guard fraction > 0 else {
                continue
            }

            let clippedRect = NSRect(x: x, y: 0, width: segmentWidth * fraction, height: segmentHeight)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: clippedRect).addClip()
            fillColor.setFill()
            backgroundPath.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

private extension QuotaColor {
    var nsColor: NSColor {
        switch self {
        case .green:
            return NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.40, alpha: 1)
        case .yellow:
            return NSColor(calibratedRed: 0.96, green: 0.73, blue: 0.20, alpha: 1)
        case .red:
            return NSColor(calibratedRed: 0.92, green: 0.26, blue: 0.24, alpha: 1)
        case .gray:
            return NSColor(calibratedWhite: 0.45, alpha: 1)
        }
    }
}
