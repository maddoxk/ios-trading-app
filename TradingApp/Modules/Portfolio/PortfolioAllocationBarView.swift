import UIKit

extension AllocationSwatch {
    var color: UIColor {
        switch self {
        case .viz1: return Theme.Color.viz1
        case .viz2: return Theme.Color.viz2
        case .viz3: return Theme.Color.viz3
        case .viz4: return Theme.Color.viz4
        case .viz5: return Theme.Color.viz5
        case .viz6: return Theme.Color.viz6
        case .viz7: return Theme.Color.viz7
        case .viz8: return Theme.Color.viz8
        case .viz9: return Theme.Color.viz9
        }
    }
}

/// Capsule-shaped bar split into one segment per slice, drawn with Core Graphics.
///
/// - Segment geometry is computed once per data or size change and cached; `draw(_:)` only fills.
/// - A small gap separates segments, so neighbors stay distinct even when colors are close.
/// - Every slice gets a minimum visible width, so a tiny holding never disappears.
/// - VoiceOver reads it as one element that summarizes the whole mix.
final class PortfolioAllocationBarView: UIView {

    static let barHeight: CGFloat = 14
    static let segmentGap: CGFloat = 2
    static let minimumSegmentWidth: CGFloat = 4

    private var segments: [(percent: Int, swatch: AllocationSwatch)] = []
    private var cachedRects: [CGRect] = []
    private var cachedWidth: CGFloat = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.barHeight)
    }

    private func setup() {
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw

        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = "Portfolio mix"
        accessibilityIdentifier = "portfolio_allocation_bar"

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: PortfolioAllocationBarView, _) in
            self.setNeedsDisplay()
        }
    }

    func configure(slices: [PortfolioAllocationSliceViewModel], accessibilityValue: String) {
        self.accessibilityValue = accessibilityValue
        let newSegments = slices.map { (percent: $0.percent, swatch: $0.swatch) }
        guard !newSegments.elementsEqual(segments, by: { $0.percent == $1.percent && $0.swatch == $1.swatch }) else {
            return
        }
        segments = newSegments
        cachedWidth = -1
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width != cachedWidth {
            setNeedsDisplay()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), !segments.isEmpty, bounds.width > 0 else { return }
        if bounds.width != cachedWidth {
            cachedRects = Self.segmentRects(
                percents: segments.map(\.percent),
                in: CGRect(x: 0, y: 0, width: bounds.width, height: Self.barHeight)
            )
            cachedWidth = bounds.width
        }

        let barRect = CGRect(x: 0, y: (bounds.height - Self.barHeight) / 2, width: bounds.width, height: Self.barHeight)
        context.saveGState()
        UIBezierPath(roundedRect: barRect, cornerRadius: Self.barHeight / 2).addClip()
        for (segment, segmentRect) in zip(segments, cachedRects) {
            segment.swatch.color.resolvedColor(with: traitCollection).setFill()
            context.fill(segmentRect.offsetBy(dx: 0, dy: barRect.minY))
        }
        context.restoreGState()
    }

    /// Splits `rect` into one rect per percent, separated by `segmentGap`.
    /// Slices narrower than `minimumSegmentWidth` are widened, and the widest slice gives up the room.
    static func segmentRects(percents: [Int], in rect: CGRect) -> [CGRect] {
        guard !percents.isEmpty else { return [] }
        let gaps = segmentGap * CGFloat(percents.count - 1)
        let available = max(rect.width - gaps, 0)
        let total = CGFloat(max(percents.reduce(0, +), 1))

        var widths = percents.map { available * CGFloat($0) / total }
        var deficit: CGFloat = 0
        for index in widths.indices where widths[index] < minimumSegmentWidth {
            deficit += minimumSegmentWidth - widths[index]
            widths[index] = minimumSegmentWidth
        }
        if deficit > 0, let widest = widths.indices.max(by: { widths[$0] < widths[$1] }) {
            widths[widest] = max(widths[widest] - deficit, minimumSegmentWidth)
        }

        var x = rect.minX
        return widths.map { width in
            defer { x += width + segmentGap }
            return CGRect(x: x, y: rect.minY, width: width, height: rect.height)
        }
    }
}
