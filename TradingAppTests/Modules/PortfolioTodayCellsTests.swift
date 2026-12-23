import UIKit
import XCTest
@testable import TradingApp

final class PortfolioTodayCellsTests: XCTestCase {

    private func summary(todayText: String?, tone: ChangeTone = .gain) -> PortfolioSummaryViewModel {
        PortfolioSummaryViewModel(
            totalValueDecimal: 10_020,
            totalValueText: "$10,020.00",
            totalPnLText: "+$20.00 (+0.20%)",
            totalReturnAccessibilityLabel: "Total return, up $20.00, 0.20 percent",
            isPositive: true,
            cashText: "$9,000.00",
            buyingPowerText: "$9,000.00",
            equitySeries: [10_000, 10_020],
            accessibilitySummary: "Portfolio total value $10,020.00",
            realizedText: "Realized from sales: $0.00",
            realizedAccessibilityLabel: "Realized from sales, $0.00, no sales yet",
            todayText: todayText,
            todayTone: tone,
            todayAccessibilityLabel: todayText.map { _ in "Today, up $12.34, 0.52 percent" }
        )
    }

    private let position = PortfolioPositionViewModel(
        symbol: "AAPL",
        sharesAndCostText: "10.1234 shares · Avg $1,234.56",
        marketValueText: "$12,345.67",
        pnlText: "+$1,234.56 (+11.11%)",
        isPositive: true,
        todayText: "Down $1,234.56 (-10.00%)",
        todayTone: .loss,
        accessibilityLabel: "AAPL, 10.1234 shares, market value $12,345.67. Today, down $1,234.56, 10.00 percent. Since you bought, up $1,234.56, 11.11 percent."
    )

    private func hosted<Cell: UICollectionViewCell>(_ cell: Cell, size: UIContentSizeCategory) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 1_200))
        window.traitOverrides.preferredContentSizeCategory = size
        window.addSubview(cell)
        window.isHidden = false
        return window
    }

    /// Fits the cell to a phone-width column the way self-sizing does and lays it out.
    private func fit(_ cell: UICollectionViewCell, width: CGFloat = 358) {
        let height = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        cell.frame = CGRect(x: 0, y: 0, width: width, height: height)
        cell.layoutIfNeeded()
    }

    /// Every label in `view` shows all of its text: nothing is cut off or pushed outside the cell.
    private func assertNothingTruncated(in view: UIView, cell: UIView, file: StaticString = #filePath, line: UInt = #line) {
        for label in allLabels(in: view) where !label.isHiddenInHierarchy && !(label.text ?? "").isEmpty {
            let frame = label.convert(label.bounds, to: cell)
            XCTAssertLessThanOrEqual(frame.maxX, cell.bounds.maxX + 0.5, "\(label.text ?? "") overflows", file: file, line: line)
            let needed = label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
            XCTAssertGreaterThanOrEqual(label.bounds.height + 0.5, needed, "\(label.text ?? "") is truncated", file: file, line: line)
        }
    }

    private func allLabels(in view: UIView) -> [UILabel] {
        view.subviews.flatMap { sub -> [UILabel] in
            (sub as? UILabel).map { [$0] } ?? allLabels(in: sub)
        }
    }

    // MARK: - Header

    func testHeaderShowsTheTodayLineWithItsGlyphWordsAndInfoButton() throws {
        let cell = PortfolioHeaderCell(frame: CGRect(x: 0, y: 0, width: 358, height: 400))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        cell.configure(with: summary(todayText: "Up $12.34 (+0.52%)"))

        let line = try XCTUnwrap(cell.todayLabel.attributedText)
        XCTAssertEqual(line.string, "Today \u{FFFC} Up $12.34 (+0.52%)", "Label, glyph, then the words")
        XCTAssertNotNil(line.attribute(.attachment, at: "Today ".count, effectiveRange: nil) as? NSTextAttachment)
        XCTAssertEqual(cell.todayLabel.accessibilityLabel, "Today, up $12.34, 0.52 percent")
        XCTAssertEqual(cell.todayLabel.accessibilityIdentifier, "portfolio_today_change")
        XCTAssertTrue(cell.todayLabel.accessibilityTraits.contains(.updatesFrequently))
        XCTAssertFalse(cell.todayLabel.isHiddenInHierarchy)

        let info = try XCTUnwrap(allButtons(in: cell).first { $0.key == .todaysChange })
        XCTAssertEqual(info.accessibilityLabel, "What is today's change?")
        var tapped: [GlossaryKey] = []
        cell.onInfoTap = { tapped.append($0) }
        info.sendActions(for: .touchUpInside)
        XCTAssertEqual(tapped, [.todaysChange])
    }

    func testHeaderHidesTheTodayLineWithNoHoldingsAndShowsItAgainOnReuse() {
        let cell = PortfolioHeaderCell(frame: CGRect(x: 0, y: 0, width: 358, height: 400))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        cell.configure(with: summary(todayText: nil))
        XCTAssertTrue(cell.todayLabel.isHiddenInHierarchy, "No \"$0.00\" line for an all-cash account")
        XCTAssertNil(cell.todayLabel.attributedText)
        XCTAssertEqual(allButtons(in: cell).first { $0.key == .todaysChange }?.isHiddenInHierarchy, true, "Its info button hides too")

        cell.configure(with: summary(todayText: "No change", tone: .even))
        XCTAssertFalse(cell.todayLabel.isHiddenInHierarchy)
        XCTAssertEqual(cell.todayLabel.attributedText?.string, "Today \u{FFFC} No change")
    }

    func testHeaderWrapsInsteadOfTruncatingAtTheLargestTextSize() {
        let cell = PortfolioHeaderCell(frame: CGRect(x: 0, y: 0, width: 358, height: 400))
        let window = hosted(cell, size: .accessibilityExtraExtraExtraLarge)
        defer { window.isHidden = true }
        cell.configure(with: summary(todayText: "Down $12,345.67 (-12.34%)", tone: .loss))
        fit(cell)

        XCTAssertGreaterThan(cell.todayLabel.bounds.height, cell.todayLabel.font.lineHeight * 1.5, "The line wraps")
        assertNothingTruncated(in: cell.contentView, cell: cell)
    }

    func testTotalReturnIsLabelledAndReadAsOneElement() throws {
        let cell = PortfolioHeaderCell(frame: CGRect(x: 0, y: 0, width: 358, height: 400))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        let vm = summary(todayText: "Up $12.34 (+0.52%)")
        cell.configure(with: vm)
        fit(cell)

        let caption = try XCTUnwrap(allLabels(in: cell.contentView).first { $0.text == "Total return" })
        let group = try XCTUnwrap(caption.superview as? UIStackView)
        XCTAssertTrue(group.isAccessibilityElement, "Caption and tag are one VoiceOver stop")
        XCTAssertEqual(group.accessibilityLabel, vm.totalReturnAccessibilityLabel)
        XCTAssertEqual(group.accessibilityLabel, "Total return, up $20.00, 0.20 percent")
        XCTAssertTrue(group.arrangedSubviews.contains { $0 is AppTagView }, "The tag sits in the group")
        let captionFrame = caption.convert(caption.bounds, to: cell)
        let tag = try XCTUnwrap(group.arrangedSubviews.first { $0 is AppTagView })
        let tagFrame = tag.convert(tag.bounds, to: cell)
        XCTAssertLessThan(captionFrame.maxX, tagFrame.minX + 0.5, "Side by side at the default size")
    }

    func testTotalReturnCaptionStacksAboveItsTagAtTheLargestTextSize() throws {
        let cell = PortfolioHeaderCell(frame: CGRect(x: 0, y: 0, width: 358, height: 400))
        let window = hosted(cell, size: .accessibilityExtraExtraExtraLarge)
        defer { window.isHidden = true }
        cell.configure(with: summary(todayText: "Up $12.34 (+0.52%)"))
        fit(cell)

        let caption = try XCTUnwrap(allLabels(in: cell.contentView).first { $0.text == "Total return" })
        let group = try XCTUnwrap(caption.superview as? UIStackView)
        let tag = try XCTUnwrap(group.arrangedSubviews.first { $0 is AppTagView })
        let captionFrame = caption.convert(caption.bounds, to: cell)
        let tagFrame = tag.convert(tag.bounds, to: cell)
        XCTAssertLessThanOrEqual(captionFrame.maxY, tagFrame.minY + 0.5, "The caption sits above the tag")
        XCTAssertLessThanOrEqual(tagFrame.maxX, cell.bounds.maxX + 0.5)
        assertNothingTruncated(in: group, cell: cell)
    }

    // MARK: - Position row

    func testPositionRowLabelsTodayAndSinceYouBoughtSeparately() throws {
        let cell = PortfolioPositionCell(frame: CGRect(x: 0, y: 0, width: 358, height: 140))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        cell.configure(with: position)
        fit(cell)

        let texts = allLabels(in: cell.contentView).compactMap(\.text)
        XCTAssertTrue(texts.contains("Today"))
        XCTAssertTrue(texts.contains("Since you bought"))
        XCTAssertTrue(texts.contains("+$1,234.56 (+11.11%)"))
        XCTAssertEqual(cell.todayLabel.attributedText?.string, "\u{FFFC} Down $1,234.56 (-10.00%)")
        XCTAssertTrue(cell.isAccessibilityElement, "One VoiceOver stop per row")
        XCTAssertTrue(cell.accessibilityTraits.contains(.updatesFrequently))
        XCTAssertEqual(cell.accessibilityLabel, position.accessibilityLabel)
        assertNothingTruncated(in: cell.contentView, cell: cell)

        // Before the first quote there's no today figure, and its label hides with it.
        cell.configure(with: PortfolioPositionViewModel(
            symbol: "MSFT", sharesAndCostText: "1 share · Avg $400.00", marketValueText: "$400.00",
            pnlText: "$0.00 (0.00%)", isPositive: true, todayText: nil, todayTone: .even,
            accessibilityLabel: "MSFT, 1 share, market value $400.00. Since you bought, no change."
        ))
        XCTAssertTrue(cell.todayLabel.isHiddenInHierarchy)
        XCTAssertFalse(allLabels(in: cell.contentView).contains { $0.text == "Today" && !$0.isHiddenInHierarchy })
    }

    func testPositionRowStacksAndWrapsAtTheLargestTextSize() {
        let regularCell = PortfolioPositionCell(frame: CGRect(x: 0, y: 0, width: 358, height: 140))
        let regularWindow = hosted(regularCell, size: .large)
        regularCell.configure(with: position)
        fit(regularCell)
        regularWindow.isHidden = true

        let cell = PortfolioPositionCell(frame: CGRect(x: 0, y: 0, width: 358, height: 140))
        let window = hosted(cell, size: .accessibilityExtraExtraExtraLarge)
        defer { window.isHidden = true }
        cell.configure(with: position)
        fit(cell)

        XCTAssertGreaterThan(cell.bounds.height, regularCell.bounds.height * 1.5, "The row grows instead of clipping")
        assertNothingTruncated(in: cell.contentView, cell: cell)
        // The caption sits above its figure instead of beside it.
        let caption = allLabels(in: cell.contentView).first { $0.text == "Today" }!
        let captionFrame = caption.convert(caption.bounds, to: cell)
        let valueFrame = cell.todayLabel.convert(cell.todayLabel.bounds, to: cell)
        XCTAssertLessThanOrEqual(captionFrame.maxY, valueFrame.minY + 0.5)
    }

    // MARK: - Equal-weight card

    private let comparison = EqualWeightComparisonViewModel(
        values: .init(actualText: "$10,420.00", referenceLabel: "Spread across all 14 stocks", referenceText: "$10,310.00"),
        message: EqualWeightCopy.explainer,
        accessibilityLabel: "If you'd spread it evenly. Your portfolio, 10420 dollars. Spread across all 14 stocks, 10310 dollars. "
            + EqualWeightCopy.explainer
    )

    private func label(_ identifier: String, in cell: UIView) throws -> UILabel {
        try XCTUnwrap(allLabels(in: cell).first { $0.accessibilityIdentifier == identifier }, identifier)
    }

    func testEqualWeightCardIsOneNeutralVoiceOverElementWithBothValues() throws {
        let cell = PortfolioEqualWeightCell(frame: CGRect(x: 0, y: 0, width: 358, height: 200))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        cell.configure(with: comparison)
        fit(cell)

        XCTAssertTrue(cell.isAccessibilityElement, "Read as one element")
        XCTAssertEqual(cell.accessibilityIdentifier, "portfolio_equal_weight_card")
        XCTAssertEqual(cell.accessibilityLabel, comparison.accessibilityLabel)
        XCTAssertTrue(cell.accessibilityTraits.contains(.updatesFrequently))

        let actual = try label("portfolio_equal_weight_actual", in: cell.contentView)
        let reference = try label("portfolio_equal_weight_reference", in: cell.contentView)
        XCTAssertEqual(actual.text, "$10,420.00")
        XCTAssertEqual(reference.text, "$10,310.00")
        // Neutral: both values in the primary text color, never green/red, and no badge.
        XCTAssertEqual(actual.textColor, Theme.Color.textPrimary)
        XCTAssertEqual(reference.textColor, Theme.Color.textPrimary)
        XCTAssertFalse(cell.contentView.containsView(ofType: AppTagView.self), "No difference badge")
        XCTAssertEqual(
            allLabels(in: cell.contentView).filter { !$0.isHiddenInHierarchy }.compactMap(\.text),
            ["Your portfolio", "$10,420.00", "Spread across all 14 stocks", "$10,310.00", EqualWeightCopy.explainer]
        )

        // Side by side at the default size.
        let referenceTitle = try XCTUnwrap(allLabels(in: cell.contentView).first { $0.text == "Spread across all 14 stocks" })
        XCTAssertLessThan(
            referenceTitle.convert(referenceTitle.bounds, to: cell).maxX,
            reference.convert(reference.bounds, to: cell).minX + 0.5
        )
    }

    func testEqualWeightCardStacksValuesUnderLabelsAndWrapsAtTheLargestTextSize() throws {
        let cell = PortfolioEqualWeightCell(frame: CGRect(x: 0, y: 0, width: 358, height: 200))
        let window = hosted(cell, size: .accessibilityExtraExtraExtraLarge)
        defer { window.isHidden = true }
        cell.configure(with: comparison)
        fit(cell)

        let referenceTitle = try XCTUnwrap(allLabels(in: cell.contentView).first { $0.text == "Spread across all 14 stocks" })
        let reference = try label("portfolio_equal_weight_reference", in: cell.contentView)
        XCTAssertLessThanOrEqual(
            referenceTitle.convert(referenceTitle.bounds, to: cell).maxY,
            reference.convert(reference.bounds, to: cell).minY + 0.5,
            "The value sits under its label"
        )
        XCTAssertGreaterThan(cell.messageLabel.bounds.height, cell.messageLabel.font.lineHeight * 1.5, "The explainer wraps")
        assertNothingTruncated(in: cell.contentView, cell: cell)
    }

    func testEqualWeightCardEmptyStateHidesTheValuesAndComesBackOnReuse() throws {
        let cell = PortfolioEqualWeightCell(frame: CGRect(x: 0, y: 0, width: 358, height: 200))
        let window = hosted(cell, size: .large)
        defer { window.isHidden = true }
        let empty = EqualWeightComparisonViewModel(
            values: nil,
            message: EqualWeightCopy.noStartPrices,
            accessibilityLabel: "If you'd spread it evenly. \(EqualWeightCopy.noStartPrices)"
        )
        cell.configure(with: empty)
        fit(cell)
        XCTAssertTrue(try label("portfolio_equal_weight_actual", in: cell.contentView).isHiddenInHierarchy)
        XCTAssertTrue(try label("portfolio_equal_weight_reference", in: cell.contentView).isHiddenInHierarchy)
        XCTAssertEqual(cell.messageLabel.text, EqualWeightCopy.noStartPrices)
        XCTAssertEqual(cell.accessibilityLabel, empty.accessibilityLabel)

        cell.configure(with: comparison)
        XCTAssertFalse(try label("portfolio_equal_weight_actual", in: cell.contentView).isHiddenInHierarchy)
        XCTAssertEqual(cell.messageLabel.text, EqualWeightCopy.explainer)
    }

    func testSectionHeaderTitleWrapsInsteadOfTruncatingAtTheLargestTextSize() throws {
        let header = AppSectionHeaderView()
        header.translatesAutoresizingMaskIntoConstraints = false
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        window.addSubview(header)
        window.isHidden = false
        defer { window.isHidden = true }
        header.widthAnchor.constraint(equalToConstant: 358).isActive = true
        header.configure(title: EqualWeightCopy.title, info: .equalWeightComparison)
        header.layoutIfNeeded()
        let title = try XCTUnwrap(allLabels(in: header).first)
        XCTAssertGreaterThan(title.bounds.height, title.font.lineHeight * 1.5, "The title wraps")
        assertNothingTruncated(in: header, cell: header)
        XCTAssertEqual(allButtons(in: header).first?.accessibilityIdentifier, "info_equal_weight_comparison")
    }

    private func allButtons(in view: UIView) -> [AppInfoButton] {
        view.subviews.flatMap { sub -> [AppInfoButton] in
            (sub as? AppInfoButton).map { [$0] } ?? allButtons(in: sub)
        }
    }
}

private extension UIView {
    /// Hidden itself or inside a hidden stack row.
    var isHiddenInHierarchy: Bool {
        sequence(first: self, next: \.superview).contains { $0.isHidden }
    }

    func containsView<T: UIView>(ofType type: T.Type) -> Bool {
        subviews.contains { $0 is T || $0.containsView(ofType: type) }
    }
}
