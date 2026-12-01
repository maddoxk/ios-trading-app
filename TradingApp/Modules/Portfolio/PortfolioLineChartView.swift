import UIKit

/// Portfolio equity line chart that animates in on first appearance using `CAShapeLayer` `strokeEnd` (0 -> 1).
final class PortfolioLineChartView: UIView {

    private let baselineLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()

    private var points: [Double] = []
    private var isPositive: Bool = true
    private var hasAnimatedInitialDraw = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear

        baselineLayer.fillColor = UIColor.clear.cgColor
        baselineLayer.lineWidth = 1
        baselineLayer.lineDashPattern = [3, 3]
        layer.addSublayer(baselineLayer)

        lineLayer.fillColor = UIColor.clear.cgColor
        lineLayer.lineWidth = 2.0
        lineLayer.lineCap = .round
        lineLayer.lineJoin = .round
        layer.addSublayer(lineLayer)

        isAccessibilityElement = true
        accessibilityIdentifier = "portfolio_line_chart"

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: PortfolioLineChartView, _) in
            self.updateColors()
        }
    }

    func configure(points: [Double], isPositive: Bool) {
        self.points = points
        self.isPositive = isPositive
        updateColors()
        rebuildPath(animateIfFirst: true)
        updateAccessibilityLabel()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        baselineLayer.frame = bounds
        lineLayer.frame = bounds
        rebuildPath(animateIfFirst: false)
    }

    private func updateColors() {
        baselineLayer.strokeColor = Theme.Color.borderSubtle.resolvedColor(with: traitCollection).cgColor
        lineLayer.strokeColor = (isPositive ? Theme.Color.marketUp : Theme.Color.marketDown)
            .resolvedColor(with: traitCollection)
            .cgColor
    }

    private func rebuildPath(animateIfFirst: Bool) {
        guard bounds.width > 16, bounds.height > 16, points.count >= 2 else { return }

        let inset = bounds.insetBy(dx: 4, dy: 8)
        let minVal = points.min() ?? 0
        let maxVal = points.max() ?? 1
        let span = max(maxVal - minVal, 1.0)

        let baselineNorm = (points[0] - minVal) / span
        let baselineY = inset.maxY - CGFloat(baselineNorm) * inset.height
        let basePath = UIBezierPath()
        basePath.move(to: CGPoint(x: inset.minX, y: baselineY))
        basePath.addLine(to: CGPoint(x: inset.maxX, y: baselineY))
        baselineLayer.path = basePath.cgPath

        let curve = UIBezierPath()
        let stepX = inset.width / CGFloat(points.count - 1)
        for (idx, val) in points.enumerated() {
            let x = inset.minX + CGFloat(idx) * stepX
            let normY = (val - minVal) / span
            let y = inset.maxY - CGFloat(normY) * inset.height
            let pt = CGPoint(x: x, y: y)
            if idx == 0 {
                curve.move(to: pt)
            } else {
                curve.addLine(to: pt)
            }
        }

        lineLayer.path = curve.cgPath

        if animateIfFirst && !hasAnimatedInitialDraw {
            hasAnimatedInitialDraw = true
            let anim = CABasicAnimation(keyPath: "strokeEnd")
            anim.fromValue = 0
            anim.toValue = 1
            anim.duration = 0.65
            anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
            lineLayer.strokeEnd = 1
            lineLayer.add(anim, forKey: "strokeDrawIn")
        }
    }

    private func updateAccessibilityLabel() {
        guard let first = points.first, let last = points.last else {
            accessibilityLabel = "Portfolio equity line chart"
            return
        }
        let trend = last >= first ? "up" : "down"
        accessibilityLabel = "Portfolio equity chart, trending \(trend), current value \(Formatters.currency(Decimal(last)))"
    }
}
