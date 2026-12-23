import UIKit
import XCTest
@testable import TradingApp

final class PortfolioOrderCellTests: XCTestCase {

    private let sale = PortfolioOrderViewModel(
        id: UUID(),
        symbol: "AAPL",
        side: .sell,
        sideBadgeText: "SELL",
        detailText: "4 shares @ $110.00",
        totalText: "$440.00",
        timestampText: "Nov 14, 22:13",
        realizedText: "Made $40.00 (+10.00%)",
        realizedTone: .gain,
        accessibilityLabel: "Sold 4 shares of AAPL at $110.00 each, $440.00 total. Made $40.00, up 10.00 percent. Nov 14, 22:13"
    )

    /// The glyph image and the font of the words, as the label holds them now.
    private func realizedLine(in cell: PortfolioOrderCell) throws -> (glyph: CGSize, font: UIFont) {
        let line = try XCTUnwrap(cell.realizedLabel.attributedText)
        let attachment = try XCTUnwrap(line.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)
        let glyph = try XCTUnwrap(attachment.image).size
        let font = try XCTUnwrap(line.attribute(.font, at: line.length - 1, effectiveRange: nil) as? UIFont)
        return (glyph, font)
    }

    func testRealizedLineRebuildsWhenTheTextSizeChangesWithoutReconfiguring() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.traitOverrides.preferredContentSizeCategory = .large
        let cell = PortfolioOrderCell(frame: CGRect(x: 0, y: 0, width: 390, height: 160))
        window.addSubview(cell)
        window.isHidden = false
        defer { window.isHidden = true }
        cell.layoutIfNeeded()
        cell.configure(with: sale)

        let regular = try realizedLine(in: cell)
        XCTAssertEqual(
            regular.font.pointSize,
            Theme.Font.dataStrong(compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize,
            accuracy: 0.01
        )

        // Only the text size changes: the cell is not configured again.
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        window.layoutIfNeeded()
        cell.layoutIfNeeded()

        let largest = try realizedLine(in: cell)
        let expected = Theme.Font.dataStrong(compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        XCTAssertEqual(largest.font.pointSize, expected.pointSize, accuracy: 0.01, "The words follow the new size")
        XCTAssertGreaterThan(largest.font.pointSize, regular.font.pointSize)
        XCTAssertGreaterThan(largest.glyph.height, regular.glyph.height * 1.5, "The glyph grows with the words")

        // Same words, and VoiceOver still reads the whole row.
        XCTAssertEqual(cell.realizedLabel.attributedText?.string.hasSuffix("Made $40.00 (+10.00%)"), true)
        XCTAssertFalse(cell.realizedLabel.isHidden)
        XCTAssertTrue(cell.realizedLabel.adjustsFontForContentSizeCategory)
        XCTAssertTrue(cell.isAccessibilityElement)
        XCTAssertEqual(cell.accessibilityLabel, sale.accessibilityLabel)
    }

    func testBuyRowsKeepTheRealizedLineHiddenAcrossTextSizeChanges() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        let cell = PortfolioOrderCell(frame: CGRect(x: 0, y: 0, width: 390, height: 160))
        window.addSubview(cell)
        window.isHidden = false
        defer { window.isHidden = true }
        cell.configure(with: sale)
        cell.configure(with: PortfolioOrderViewModel(
            id: UUID(), symbol: "AAPL", side: .buy, sideBadgeText: "BUY", detailText: "10 shares @ $100.00",
            totalText: "$1,000.00", timestampText: "Nov 14, 22:13", realizedText: nil, realizedTone: nil,
            accessibilityLabel: "Bought 10 shares of AAPL at $100.00 each, $1,000.00 total. Nov 14, 22:13"
        ))

        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        window.layoutIfNeeded()
        cell.layoutIfNeeded()

        XCTAssertTrue(cell.realizedLabel.isHidden, "A reused sell cell doesn't bring back its old line")
        XCTAssertNil(cell.realizedLabel.attributedText)
    }
}
