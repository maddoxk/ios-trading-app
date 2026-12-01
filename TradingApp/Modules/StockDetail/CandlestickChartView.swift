import UIKit

/// Pure geometry model for a rendered candlestick bar, cached whenever candles or bounds change.
struct CandlestickGeometry: Equatable {
    let candle: Candle
    let centerX: CGFloat
    let wickTopY: CGFloat
    let wickBottomY: CGFloat
    let bodyRect: CGRect
    let closeY: CGFloat
    let isBullish: Bool
}

/// Core Graphics candlestick chart with 4 horizontal grid lines, right-aligned price labels,
/// cached geometry, and long-press crosshair scrubbing with haptic feedback.
final class CandlestickChartView: UIView {

    var onScrubChanged: ((Candle?) -> Void)?

    private var candles: [Candle] = []
    private var cachedGeometry: [CandlestickGeometry] = []
    private var cachedGridLines: [(y: CGFloat, label: String)] = []
    private var cachedSize: CGSize = .zero
    private var plotRect: CGRect = .zero

    private var scrubbedIndex: Int?
    private let stepHaptic = TactileStepHaptic(minimumInterval: 0.045)

    private let tooltipView = UIView()
    private let tooltipLabel = UILabel()
    private var tooltipLeadingConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = Theme.Color.surfacePanel
        layer.cornerRadius = Theme.Radius.md
        layer.borderWidth = Theme.Border.hairline
        layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: traitCollection).cgColor
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityIdentifier = "stock_detail_candlestick_chart"

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: CandlestickChartView, _) in
            self.layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: self.traitCollection).cgColor
            self.setNeedsDisplay()
        }

        // Floating Meridian tooltip for scrubbing OHLC readout
        tooltipView.backgroundColor = Theme.Color.surfaceTooltip
        tooltipView.layer.cornerRadius = Theme.Radius.sm
        tooltipView.isHidden = true
        tooltipView.translatesAutoresizingMaskIntoConstraints = false

        tooltipLabel.font = Theme.Font.data
        tooltipLabel.textColor = Theme.Color.textOnTooltip
        tooltipLabel.adjustsFontForContentSizeCategory = true
        tooltipLabel.numberOfLines = 1
        tooltipView.addSubview(tooltipLabel)
        tooltipLabel.pinEdges(
            to: tooltipView,
            insets: UIEdgeInsets(top: Theme.Space.s1, left: Theme.Space.s2, bottom: Theme.Space.s1, right: Theme.Space.s2)
        )

        addSubview(tooltipView)
        let leading = tooltipView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: Theme.Space.s2)
        tooltipLeadingConstraint = leading
        NSLayoutConstraint.activate([
            tooltipView.topAnchor.constraint(equalTo: topAnchor, constant: Theme.Space.s2),
            leading,
            tooltipView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Theme.Space.s2)
        ])

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.12
        longPress.allowableMovement = 200
        addGestureRecognizer(longPress)
    }

    func update(candles: [Candle]) {
        guard self.candles != candles else { return }
        self.candles = candles
        recomputeGeometryIfNeeded(force: true)
        updateAccessibilitySummary()
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != cachedSize {
            recomputeGeometryIfNeeded(force: true)
            setNeedsDisplay()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        recomputeGeometryIfNeeded(force: false)

        guard !cachedGeometry.isEmpty else { return }

        // 1. Horizontal grid lines & right-aligned price labels
        let gridColor = Theme.Color.borderSubtle.resolvedColor(with: traitCollection).cgColor
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: Theme.Font.data,
            .foregroundColor: Theme.Color.textSecondary.resolvedColor(with: traitCollection)
        ]

        for line in cachedGridLines {
            ctx.saveGState()
            ctx.setStrokeColor(gridColor)
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: plotRect.minX, y: line.y))
            ctx.addLine(to: CGPoint(x: plotRect.maxX, y: line.y))
            ctx.strokePath()
            ctx.restoreGState()

            let text = NSString(string: line.label)
            let textSize = text.size(withAttributes: labelAttrs)
            let textPoint = CGPoint(
                x: bounds.width - Theme.Space.s2 - textSize.width,
                y: line.y - textSize.height / 2
            )
            text.draw(at: textPoint, withAttributes: labelAttrs)
        }

        // 2. Candlestick wicks (1pt) and bodies
        let upColor = Theme.Color.marketUp.resolvedColor(with: traitCollection).cgColor
        let downColor = Theme.Color.marketDown.resolvedColor(with: traitCollection).cgColor

        for bar in cachedGeometry {
            let color = bar.isBullish ? upColor : downColor
            ctx.saveGState()
            ctx.setStrokeColor(color)
            ctx.setFillColor(color)
            ctx.setLineWidth(1)

            ctx.move(to: CGPoint(x: bar.centerX, y: bar.wickTopY))
            ctx.addLine(to: CGPoint(x: bar.centerX, y: bar.wickBottomY))
            ctx.strokePath()

            ctx.fill(bar.bodyRect)
            ctx.restoreGState()
        }

        // 3. Scrubbing crosshair
        if let idx = scrubbedIndex, cachedGeometry.indices.contains(idx) {
            let active = cachedGeometry[idx]
            let accentColor = Theme.Color.accent.resolvedColor(with: traitCollection).cgColor
            ctx.saveGState()
            ctx.setStrokeColor(accentColor)
            ctx.setLineWidth(1.5)
            ctx.setLineDash(phase: 0, lengths: [3, 3])
            ctx.move(to: CGPoint(x: active.centerX, y: plotRect.minY))
            ctx.addLine(to: CGPoint(x: active.centerX, y: plotRect.maxY))
            ctx.strokePath()

            ctx.setLineDash(phase: 0, lengths: [])
            ctx.setFillColor(accentColor)
            let dotRect = CGRect(x: active.centerX - 4, y: active.closeY - 4, width: 8, height: 8)
            ctx.fillEllipse(in: dotRect)
            ctx.restoreGState()
        }
    }

    // MARK: - Geometry Caching

    private func recomputeGeometryIfNeeded(force: Bool) {
        guard force || bounds.size != cachedSize else { return }
        cachedSize = bounds.size

        guard bounds.width > 80, bounds.height > 60, !candles.isEmpty else {
            cachedGeometry = []
            cachedGridLines = []
            return
        }

        let rightLabelWidth: CGFloat = 64
        plotRect = CGRect(
            x: Theme.Space.s3,
            y: Theme.Space.s6 + Theme.Space.s2,
            width: bounds.width - Theme.Space.s3 - rightLabelWidth - Theme.Space.s2,
            height: bounds.height - (Theme.Space.s6 + Theme.Space.s2) - Theme.Space.s3
        )

        let rawMin = candles.map { $0.low.doubleValue }.min() ?? 0
        let rawMax = candles.map { $0.high.doubleValue }.max() ?? 1
        let rawSpan = max(rawMax - rawMin, 0.01)
        let padding = rawSpan * 0.05
        let minPrice = rawMin - padding
        let maxPrice = rawMax + padding
        let priceSpan = max(maxPrice - minPrice, 0.01)

        func yFor(_ price: Double) -> CGFloat {
            let norm = (price - minPrice) / priceSpan
            return plotRect.maxY - CGFloat(norm) * plotRect.height
        }

        // 4 evenly spaced horizontal grid lines
        var grids: [(CGFloat, String)] = []
        for step in 0..<4 {
            let frac = Double(step) / 3.0
            let price = minPrice + frac * priceSpan
            let y = yFor(price)
            let label = Formatters.currency(Decimal(price).rounded(scale: 2))
            grids.append((y, label))
        }
        cachedGridLines = grids

        let count = candles.count
        let slotWidth = plotRect.width / CGFloat(max(count, 1))
        let bodyWidth = max(2.0, min(10.0, slotWidth * 0.65))

        var bars: [CandlestickGeometry] = []
        bars.reserveCapacity(count)

        for (index, candle) in candles.enumerated() {
            let centerX = plotRect.minX + (CGFloat(index) + 0.5) * slotWidth
            let highY = yFor(candle.high.doubleValue)
            let lowY = yFor(candle.low.doubleValue)
            let openY = yFor(candle.open.doubleValue)
            let closeY = yFor(candle.close.doubleValue)

            let topY = min(openY, closeY)
            let bodyHeight = max(1.5, abs(closeY - openY))
            let bodyRect = CGRect(
                x: centerX - bodyWidth / 2.0,
                y: topY,
                width: bodyWidth,
                height: bodyHeight
            )

            bars.append(CandlestickGeometry(
                candle: candle,
                centerX: centerX,
                wickTopY: highY,
                wickBottomY: lowY,
                bodyRect: bodyRect,
                closeY: closeY,
                isBullish: candle.isBullish
            ))
        }

        cachedGeometry = bars
    }

    // MARK: - Long-Press Scrubbing

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            stepHaptic.reset()
            stepHaptic.prepare()
            TactileFeedback.impact(.light, intensity: 0.65)
            updateScrub(at: gesture.location(in: self))
        case .changed:
            updateScrub(at: gesture.location(in: self))
        case .ended, .cancelled, .failed:
            scrubbedIndex = nil
            stepHaptic.reset()
            tooltipView.isHidden = true
            onScrubChanged?(nil)
            TactilePhysics.spring(duration: 0.35, dampingRatio: 0.82, animations: {
                self.transform = .identity
            })
            setNeedsDisplay()
        default:
            break
        }
    }

    private func updateScrub(at point: CGPoint) {
        guard !cachedGeometry.isEmpty, plotRect.width > 0 else { return }

        // Rubber-band edge resistance when dragging past left/right chart bounds
        if point.x < plotRect.minX {
            let overscroll = point.x - plotRect.minX
            transform = CGAffineTransform(translationX: TactilePhysics.rubberBand(offset: overscroll, limit: 18), y: 0)
        } else if point.x > plotRect.maxX {
            let overscroll = point.x - plotRect.maxX
            transform = CGAffineTransform(translationX: TactilePhysics.rubberBand(offset: overscroll, limit: 18), y: 0)
        } else if transform != .identity {
            transform = .identity
        }

        let clampedX = min(max(point.x, plotRect.minX), plotRect.maxX)
        let ratio = (clampedX - plotRect.minX) / plotRect.width
        let index = min(max(Int(ratio * CGFloat(cachedGeometry.count)), 0), cachedGeometry.count - 1)

        if scrubbedIndex != index {
            scrubbedIndex = index
            stepHaptic.stepChanged(to: index)

            let candle = cachedGeometry[index].candle
            let o = Formatters.currency(candle.open)
            let h = Formatters.currency(candle.high)
            let l = Formatters.currency(candle.low)
            let c = Formatters.currency(candle.close)
            let t = Formatters.time(candle.timestamp)
            tooltipLabel.text = "O \(o)  H \(h)  L \(l)  C \(c) · \(t)"
            tooltipView.isHidden = false

            let halfTooltip = max(tooltipView.bounds.width / 2, 110)
            let desiredLeading = min(
                max(cachedGeometry[index].centerX - halfTooltip, Theme.Space.s2),
                max(Theme.Space.s2, bounds.width - halfTooltip * 2 - Theme.Space.s2)
            )
            tooltipLeadingConstraint?.constant = desiredLeading
            onScrubChanged?(candle)
            setNeedsDisplay()
        }
    }

    private func updateAccessibilitySummary() {
        guard let first = candles.first, let last = candles.last else {
            accessibilityLabel = "Candlestick chart, no data available"
            return
        }
        let low = candles.map(\.low).min() ?? last.low
        let high = candles.map(\.high).max() ?? last.high
        let trend = last.close >= first.open ? "up" : "down"
        accessibilityLabel = "Candlestick chart, \(candles.count) periods, trending \(trend), low \(Formatters.currency(low)), high \(Formatters.currency(high)), latest \(Formatters.currency(last.close))"
    }
}
