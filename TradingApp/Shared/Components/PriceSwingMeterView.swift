import UIKit

/// A 3-segment "Price swings" meter with the band name beside it, e.g. ■■□ Moderate.
///
/// - Meaning never rests on color: filled segments are solid `accent`, empty ones are an outline
///   in `textSecondary`, and the band name is always shown as text.
/// - One VoiceOver element that reads "Price swings: Moderate". Segments aren't exposed.
/// - Segments scale with Dynamic Type; the band name wraps instead of truncating.
final class PriceSwingMeterView: UIView {

    static let segmentCount = PriceSwingBand.levelCount

    /// Base segment size at the default text size, scaled with `.body`.
    private static let baseSegmentSize = CGSize(width: 18, height: 8)
    private static let outlineWidth: CGFloat = 1.5

    private(set) var segments: [UIView] = []
    let bandLabel = UILabel()
    private let segmentStack = UIStackView()
    private var segmentWidthConstraints: [NSLayoutConstraint] = []
    private var segmentHeightConstraints: [NSLayoutConstraint] = []
    private(set) var filledCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        segmentStack.axis = .horizontal
        segmentStack.spacing = Theme.Space.s1
        segmentStack.alignment = .center
        segmentStack.setContentHuggingPriority(.required, for: .horizontal)
        segmentStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        for _ in 0..<Self.segmentCount {
            let segment = UIView()
            segment.translatesAutoresizingMaskIntoConstraints = false
            segment.layer.cornerRadius = 2
            segment.isAccessibilityElement = false
            let width = segment.widthAnchor.constraint(equalToConstant: Self.baseSegmentSize.width)
            let height = segment.heightAnchor.constraint(equalToConstant: Self.baseSegmentSize.height)
            segmentWidthConstraints.append(width)
            segmentHeightConstraints.append(height)
            segments.append(segment)
            segmentStack.addArrangedSubview(segment)
        }
        NSLayoutConstraint.activate(segmentWidthConstraints + segmentHeightConstraints)

        bandLabel.font = Theme.Font.title
        bandLabel.textColor = Theme.Color.textPrimary
        bandLabel.adjustsFontForContentSizeCategory = true
        bandLabel.numberOfLines = 0

        let row = UIStackView(arrangedSubviews: [segmentStack, bandLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Theme.Space.s2
        addSubview(row)
        row.pinEdges(to: self)

        isAccessibilityElement = true
        accessibilityTraits = .staticText

        updateSegmentSize()
        updateSegmentColors()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: PriceSwingMeterView, _) in
            self.updateSegmentSize()
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: PriceSwingMeterView, _) in
            self.updateSegmentColors()
        }
    }

    func configure(level: Int, title: String, accessibilityLabel: String) {
        filledCount = min(max(level, 0), Self.segmentCount)
        bandLabel.text = title
        self.accessibilityLabel = accessibilityLabel
        updateSegmentColors()
    }

    private func updateSegmentSize() {
        let metrics = UIFontMetrics(forTextStyle: .body)
        let width = metrics.scaledValue(for: Self.baseSegmentSize.width, compatibleWith: traitCollection)
        let height = metrics.scaledValue(for: Self.baseSegmentSize.height, compatibleWith: traitCollection)
        segmentWidthConstraints.forEach { $0.constant = width }
        segmentHeightConstraints.forEach { $0.constant = height }
    }

    private func updateSegmentColors() {
        let outline = Theme.Color.textSecondary.resolvedColor(with: traitCollection).cgColor
        for (index, segment) in segments.enumerated() {
            let isFilled = index < filledCount
            segment.backgroundColor = isFilled ? Theme.Color.accent : .clear
            segment.layer.borderWidth = isFilled ? 0 : Self.outlineWidth
            segment.layer.borderColor = outline
        }
    }
}
