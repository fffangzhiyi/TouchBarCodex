@preconcurrency import AppKit

@MainActor
final class QuotaTouchBarView: NSView {
    private let primaryProgress = SegmentedProgressView()
    private let secondaryProgress = SegmentedProgressView()
    private let countdownLabel = NSTextField(labelWithString: "--")

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 30))
        setup()
        update(with: QuotaViewModel.waitingState)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func update(with state: QuotaDisplayState) {
        primaryProgress.update(percent: state.primaryRemainingPercent, color: state.primaryColor)
        secondaryProgress.update(percent: state.secondaryRemainingPercent, color: state.secondaryColor)
        countdownLabel.stringValue = state.combinedCountdownText
    }

    private func setup() {
        let root = NSStackView()
        root.orientation = .horizontal
        root.alignment = .centerY
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false

        root.addArrangedSubview(group(label: "5H", progress: primaryProgress))
        root.addArrangedSubview(group(label: "Week", progress: secondaryProgress))

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countdownLabel.textColor = .secondaryLabelColor
        countdownLabel.alignment = .left
        root.addArrangedSubview(countdownLabel)

        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func group(label: String, progress: SegmentedProgressView) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4

        let labelView = NSTextField(labelWithString: label)
        labelView.font = .systemFont(ofSize: 11, weight: .semibold)
        labelView.textColor = .labelColor
        labelView.setContentCompressionResistancePriority(.required, for: .horizontal)

        stack.addArrangedSubview(labelView)
        stack.addArrangedSubview(progress)

        return stack
    }
}
