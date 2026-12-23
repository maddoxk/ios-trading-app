import UIKit

/// "About <Company>": a plain-language description plus the "Price swings" meter.
///
/// Every label wraps (`numberOfLines = 0`) so the card grows at accessibility text sizes instead
/// of truncating; the Stock Detail scroll view takes care of the extra height.
final class StockAboutCardView: AppPanelView {

    let titleLabel = UILabel()
    let descriptionLabel = UILabel()
    let meterView = PriceSwingMeterView()
    let explainerLabel = UILabel()
    let infoButton = AppInfoButton(key: .volatility)
    private let captionLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        build()
    }

    private func build() {
        accessibilityIdentifier = "stock_about_card"

        titleLabel.font = Theme.Font.title
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header

        descriptionLabel.font = Theme.Font.body
        descriptionLabel.textColor = Theme.Color.textPrimary
        descriptionLabel.adjustsFontForContentSizeCategory = true
        descriptionLabel.numberOfLines = 0
        descriptionLabel.accessibilityIdentifier = "stock_about_description"

        captionLabel.text = PriceSwingBand.caption
        captionLabel.font = Theme.Font.small
        captionLabel.textColor = Theme.Color.textSecondary
        captionLabel.adjustsFontForContentSizeCategory = true
        captionLabel.numberOfLines = 0
        // The meter speaks "Price swings: <band>", so the caption would only repeat it.
        captionLabel.isAccessibilityElement = false

        meterView.accessibilityIdentifier = "price_swings_label"

        explainerLabel.font = Theme.Font.small
        explainerLabel.textColor = Theme.Color.textSecondary
        explainerLabel.adjustsFontForContentSizeCategory = true
        explainerLabel.numberOfLines = 0

        let captionRow = AppInfoButton.captionRow(captionLabel, button: infoButton, fillsWidth: true)

        let swingStack = UIStackView(arrangedSubviews: [captionRow, meterView, explainerLabel])
        swingStack.axis = .vertical
        swingStack.spacing = Theme.Space.s1
        swingStack.setCustomSpacing(Theme.Space.s2, after: meterView)

        let stack = UIStackView(arrangedSubviews: [titleLabel, descriptionLabel, swingStack])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s2
        stack.setCustomSpacing(Theme.Space.s3, after: descriptionLabel)
        addSubview(stack)
        // VoiceOver reads the band and its explainer before offering the "What is volatility?" button.
        accessibilityElements = [titleLabel, descriptionLabel, meterView, explainerLabel, infoButton]

        let inset = Theme.Space.s4
        stack.pinEdges(to: self, insets: UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset))
    }

    func configure(with viewModel: StockAboutViewModel) {
        titleLabel.text = viewModel.title
        descriptionLabel.text = viewModel.description
        meterView.configure(
            level: viewModel.bandLevel,
            title: viewModel.bandTitle,
            accessibilityLabel: viewModel.accessibilityLabel
        )
        explainerLabel.text = viewModel.explainer
    }
}
