import UIKit

/// panel container: `surfacePanel` fill, 1pt `borderDefault` edge, `radiusMd` (4pt).
/// Updates `layer.borderColor` dynamically when Dark/Light interface style changes.
class AppPanelView: UIView {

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

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: AppPanelView, _) in
            self.layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: self.traitCollection).cgColor
        }
    }
}
