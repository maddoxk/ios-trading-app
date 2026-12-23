import UIKit

/// A direction glyph plus words, e.g. "↗ Made $40.00 (+10.00%)" or "Today ↘ Down $3.10 (-0.13%)".
///
/// The glyph is a template SF Symbol inside the text, so it sits on the first line's baseline,
/// scales with the font and wraps with the words. It takes the market color (`marketUpText` /
/// `marketDownText` are at least 3:1 on the panel in both appearances, enough for a graphic).
/// The words stay in primary text, because the loss color is under 4.5:1 for small text on the
/// light panel, and the words carry the meaning on their own. Dynamic colors resolve when the
/// label draws, so appearance changes need no update.
final class PortfolioToneLabel: UILabel {

    /// Kept so the line can be rebuilt at a new text size without being configured again.
    private var content: (lead: String?, text: String, tone: RealizedTone)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        font = Theme.Font.dataStrong
        textColor = Theme.Color.textPrimary
        adjustsFontForContentSizeCategory = true
        numberOfLines = 0
        // The glyph is an image sized from the font when the line is built, so it doesn't follow a
        // text size change by itself. Rebuild the line so the glyph rescales with the words.
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: PortfolioToneLabel, _) in
            self.rebuild()
        }
    }

    /// `lead` is an optional label before the glyph ("Today"), in secondary text. `nil` text
    /// clears the label.
    func configure(lead: String? = nil, text: String?, tone: RealizedTone) {
        content = text.map { (lead, $0, tone) }
        rebuild()
    }

    private func rebuild() {
        // Before the label joins the hierarchy its text size can be unspecified; the app's own size
        // stands in until the trait change that follows rebuilds the line.
        let traits = traitCollection.preferredContentSizeCategory == .unspecified ? nil : traitCollection
        let font = Theme.Font.dataStrong(compatibleWith: traits)
        attributedText = content.map { Self.line(lead: $0.lead, text: $0.text, tone: $0.tone, font: font) }
    }

    private static func line(lead: String?, text: String, tone: RealizedTone, font: UIFont) -> NSAttributedString {
        let (symbol, color): (String, UIColor) = switch tone {
        case .gain: ("arrow.up.right", Theme.Color.marketUpText)
        case .loss: ("arrow.down.right", Theme.Color.marketDownText)
        case .even: ("equal", Theme.Color.textSecondary)
        }
        let line = NSMutableAttributedString()
        if let lead {
            line.append(NSAttributedString(string: "\(lead) ", attributes: [.foregroundColor: Theme.Color.textSecondary]))
        }
        let configuration = UIImage.SymbolConfiguration(font: font, scale: .small)
        if let image = UIImage(systemName: symbol, withConfiguration: configuration)?.withRenderingMode(.alwaysTemplate) {
            line.append(NSAttributedString(attachment: NSTextAttachment(image: image)))
            line.addAttribute(.foregroundColor, value: color, range: NSRange(location: line.length - 1, length: 1))
            line.append(NSAttributedString(string: " "))
        }
        line.append(NSAttributedString(string: text, attributes: [.foregroundColor: Theme.Color.textPrimary]))
        line.addAttribute(.font, value: font, range: NSRange(location: 0, length: line.length))
        return line
    }
}
