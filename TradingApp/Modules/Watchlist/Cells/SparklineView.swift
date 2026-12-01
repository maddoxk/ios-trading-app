import UIKit

/// Compact Core Graphics sparkline drawing recent price trend with a dashed baseline.
final class SparklineView: UIView {

    private var points: [Double] = []
    private var isPositive: Bool = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    func configure(points: [Double], isPositive: Bool) {
        guard self.points != points || self.isPositive != isPositive else { return }
        self.points = points
        self.isPositive = isPositive
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), points.count >= 2 else { return }

        let insetRect = rect.insetBy(dx: 2, dy: 3)
        guard insetRect.width > 0, insetRect.height > 0 else { return }

        let minVal = points.min() ?? 0
        let maxVal = points.max() ?? 0
        let span = max(maxVal - minVal, 0.0001)

        // Subtle baseline at first visible close.
        let baselineY = insetRect.maxY - CGFloat((points[0] - minVal) / span) * insetRect.height
        ctx.saveGState()
        ctx.setStrokeColor(Theme.Color.borderSubtle.resolvedColor(with: traitCollection).cgColor)
        ctx.setLineWidth(1)
        ctx.setLineDash(phase: 0, lengths: [2, 2])
        ctx.move(to: CGPoint(x: insetRect.minX, y: baselineY))
        ctx.addLine(to: CGPoint(x: insetRect.maxX, y: baselineY))
        ctx.strokePath()
        ctx.restoreGState()

        let strokeColor = (isPositive ? Theme.Color.marketUp : Theme.Color.marketDown)
            .resolvedColor(with: traitCollection)

        let path = UIBezierPath()
        let stepX = insetRect.width / CGFloat(points.count - 1)
        for (idx, value) in points.enumerated() {
            let x = insetRect.minX + CGFloat(idx) * stepX
            let normY = (value - minVal) / span
            let y = insetRect.maxY - CGFloat(normY) * insetRect.height
            let point = CGPoint(x: x, y: y)
            if idx == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        ctx.saveGState()
        ctx.setStrokeColor(strokeColor.cgColor)
        ctx.setLineWidth(1.5)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(path.cgPath)
        ctx.strokePath()
        ctx.restoreGState()
    }
}
