import UIKit

/// One welcome page: decorative glyph, title, body, optional note and numbered steps.
///
/// Each page scrolls vertically on its own, so nothing truncates at accessibility text sizes.
/// Short content sits centered; long content starts at the top and scrolls.
final class OnboardingPageView: UIView {

    let titleLabel = UILabel()

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let stack = UIStackView()
    /// Internal so tests can check it sits on the leading edge in both layout directions.
    let glyphView = UIImageView()
    /// Full-width row that pins the glyph to the leading edge (the right edge in right-to-left languages).
    private let glyphRow = UIView()
    private let bodyLabel = UILabel()
    private let noteLabel = UILabel()
    private let stepsStack = UIStackView()
    private var page: OnboardingPageViewModel?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(frame:)")
    }

    func configure(with page: OnboardingPageViewModel) {
        guard page != self.page else { return }
        self.page = page
        accessibilityIdentifier = page.accessibilityIdentifier

        glyphView.image = UIImage(systemName: page.symbolName)

        titleLabel.text = page.title
        titleLabel.accessibilityLabel = page.titleAccessibilityLabel
        titleLabel.accessibilityIdentifier = "\(page.accessibilityIdentifier)_title"

        bodyLabel.text = page.body
        bodyLabel.accessibilityLabel = page.bodyAccessibilityLabel
        bodyLabel.accessibilityIdentifier = "\(page.accessibilityIdentifier)_body"

        noteLabel.text = page.note
        noteLabel.isHidden = page.note == nil
        noteLabel.accessibilityIdentifier = "\(page.accessibilityIdentifier)_note"

        stepsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, step) in page.steps.enumerated() {
            let row = OnboardingStepRow(step: step)
            row.accessibilityIdentifier = "\(page.accessibilityIdentifier)_step_\(index + 1)"
            stepsStack.addArrangedSubview(row)
        }
        stepsStack.isHidden = page.steps.isEmpty
    }

    /// Hints that a long page (large text sizes) scrolls.
    func flashScrollIndicators() {
        scrollView.flashScrollIndicators()
    }

    func scrollToTop() {
        scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: false)
    }

    private func setup() {
        scrollView.alwaysBounceVertical = false
        scrollView.showsHorizontalScrollIndicator = false
        addSubview(scrollView)
        scrollView.pinEdges(to: self)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        // The glyph only illustrates the title, so VoiceOver skips it.
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)
        glyphView.preferredSymbolConfiguration = symbolConfig
        glyphView.tintColor = Theme.Color.accent
        glyphView.isAccessibilityElement = false
        glyphView.setContentHuggingPriority(.required, for: .vertical)
        glyphView.setContentHuggingPriority(.required, for: .horizontal)

        titleLabel.font = Theme.Font.display
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits.insert(.header)

        bodyLabel.font = Theme.Font.lead
        bodyLabel.textColor = Theme.Color.textPrimary
        bodyLabel.adjustsFontForContentSizeCategory = true
        bodyLabel.numberOfLines = 0

        noteLabel.font = Theme.Font.body
        noteLabel.textColor = Theme.Color.textSecondary
        noteLabel.adjustsFontForContentSizeCategory = true
        noteLabel.numberOfLines = 0

        stepsStack.axis = .vertical
        stepsStack.spacing = Theme.Space.s3

        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = Theme.Space.s3
        glyphView.translatesAutoresizingMaskIntoConstraints = false
        glyphRow.addSubview(glyphView)
        NSLayoutConstraint.activate([
            glyphView.topAnchor.constraint(equalTo: glyphRow.topAnchor),
            glyphView.bottomAnchor.constraint(equalTo: glyphRow.bottomAnchor),
            glyphView.leadingAnchor.constraint(equalTo: glyphRow.leadingAnchor),
            glyphView.trailingAnchor.constraint(lessThanOrEqualTo: glyphRow.trailingAnchor)
        ])
        [glyphRow, titleLabel, bodyLabel, noteLabel, stepsStack].forEach(stack.addArrangedSubview)
        stack.setCustomSpacing(Theme.Space.s6, after: glyphRow)
        stack.setCustomSpacing(Theme.Space.s4, after: bodyLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        // Comfortable line length on iPad: inset 24pt, but never wider than 560pt.
        let insetLeading = stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Theme.Space.s6)
        insetLeading.priority = .defaultHigh
        let fillsFrame = contentView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        fillsFrame.priority = .defaultLow
        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),
            fillsFrame,

            insetLeading,
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: Theme.Space.s6),
            stack.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            stack.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: Theme.Space.s6),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -Theme.Space.s6),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
}

/// "1  Tap a stock in your Watchlist." VoiceOver reads the row as one element: "Step 1 of 4. …".
private final class OnboardingStepRow: UIView {

    init(step: OnboardingStepViewModel) {
        super.init(frame: .zero)

        let numberLabel = UILabel()
        numberLabel.text = step.number
        numberLabel.font = Theme.Font.dataStrong
        numberLabel.adjustsFontForContentSizeCategory = true
        numberLabel.textColor = Theme.Color.textOnAction
        numberLabel.textAlignment = .center
        // Long step text must not squeeze the badge.
        numberLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        numberLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        let badge = OnboardingStepBadge()
        badge.backgroundColor = Theme.Color.actionPrimary
        badge.addSubview(numberLabel)
        numberLabel.translatesAutoresizingMaskIntoConstraints = false
        badge.translatesAutoresizingMaskIntoConstraints = false
        // Hug the number: 4pt around it, never under 28pt, always a circle.
        let snug = badge.heightAnchor.constraint(equalTo: numberLabel.heightAnchor, constant: Theme.Space.s2)
        snug.priority = .defaultLow
        NSLayoutConstraint.activate([
            snug,
            numberLabel.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            numberLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            badge.widthAnchor.constraint(equalTo: badge.heightAnchor),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 28),
            badge.heightAnchor.constraint(greaterThanOrEqualTo: numberLabel.heightAnchor, constant: Theme.Space.s2),
            badge.widthAnchor.constraint(greaterThanOrEqualTo: numberLabel.widthAnchor, constant: Theme.Space.s2)
        ])
        badge.setContentHuggingPriority(.required, for: .horizontal)
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)

        let textLabel = UILabel()
        textLabel.text = step.text
        textLabel.font = Theme.Font.body
        textLabel.textColor = Theme.Color.textPrimary
        textLabel.adjustsFontForContentSizeCategory = true
        textLabel.numberOfLines = 0

        let row = UIStackView(arrangedSubviews: [badge, textLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s3
        addSubview(row)
        row.pinEdges(to: self)

        isAccessibilityElement = true
        accessibilityLabel = step.accessibilityLabel
        accessibilityTraits = .staticText
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(step:)")
    }
}

/// Circular number badge that stays round as Dynamic Type grows it.
private final class OnboardingStepBadge: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}
