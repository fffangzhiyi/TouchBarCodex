@preconcurrency import AppKit

@MainActor
final class QuotaTouchBarView: NSView {
    private static let percentLabelWidth: CGFloat = 42

    private let primaryProgress = SegmentedProgressView()
    private let secondaryProgress = SegmentedProgressView()
    private let contextProgress = SegmentedProgressView()
    private let primaryPercentLabel = NSTextField(labelWithString: "[--]")
    private let secondaryPercentLabel = NSTextField(labelWithString: "[--]")
    private let contextPercentLabel = NSTextField(labelWithString: "[--]")
    private let countdownLabel = NSTextField(labelWithString: "--")

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 608, height: 30))
        setup()
        update(with: QuotaViewModel.waitingState)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func update(with state: QuotaDisplayState) {
        primaryProgress.update(percent: state.primaryRemainingPercent, color: state.primaryColor)
        secondaryProgress.update(percent: state.secondaryRemainingPercent, color: state.secondaryColor)
        contextProgress.update(percent: state.contextRemainingPercent, color: state.contextColor)
        primaryPercentLabel.stringValue = state.primaryPercentText
        secondaryPercentLabel.stringValue = state.secondaryPercentText
        contextPercentLabel.stringValue = state.contextPercentText
        countdownLabel.stringValue = state.combinedCountdownText
    }

    private func setup() {
        let root = NSStackView()
        root.orientation = .horizontal
        root.alignment = .centerY
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false

        root.addArrangedSubview(group(label: "5H", progress: primaryProgress, percentLabel: primaryPercentLabel))
        root.addArrangedSubview(group(label: "Week", progress: secondaryProgress, percentLabel: secondaryPercentLabel))

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countdownLabel.textColor = .secondaryLabelColor
        countdownLabel.alignment = .left
        countdownLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        root.addArrangedSubview(countdownLabel)
        root.addArrangedSubview(separator())
        root.addArrangedSubview(group(label: "Ctx", progress: contextProgress, percentLabel: contextPercentLabel))

        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func group(label: String, progress: SegmentedProgressView, percentLabel: NSTextField) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4

        let labelView = NSTextField(labelWithString: label)
        labelView.font = .systemFont(ofSize: 11, weight: .semibold)
        labelView.textColor = .labelColor
        labelView.setContentCompressionResistancePriority(.required, for: .horizontal)

        percentLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        percentLabel.textColor = .tertiaryLabelColor
        percentLabel.alignment = .right
        percentLabel.translatesAutoresizingMaskIntoConstraints = false
        percentLabel.widthAnchor.constraint(equalToConstant: Self.percentLabelWidth).isActive = true
        percentLabel.setContentHuggingPriority(.required, for: .horizontal)
        percentLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        stack.addArrangedSubview(labelView)
        stack.addArrangedSubview(progress)
        stack.addArrangedSubview(percentLabel)

        return stack
    }

    private func separator() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.white.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: 1),
            view.heightAnchor.constraint(equalToConstant: 18)
        ])
        return view
    }
}
