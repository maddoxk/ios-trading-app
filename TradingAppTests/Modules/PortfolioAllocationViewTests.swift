import XCTest
@testable import TradingApp

final class PortfolioAllocationViewTests: XCTestCase {

    func testSegmentRectsFillTheBarWithGapsAndKeepTinySlicesVisible() {
        let rect = CGRect(x: 0, y: 0, width: 204, height: 14)
        let rects = PortfolioAllocationBarView.segmentRects(percents: [60, 40, 0], in: rect)
        let gap = PortfolioAllocationBarView.segmentGap

        XCTAssertEqual(rects.count, 3)
        XCTAssertEqual(rects[2].width, PortfolioAllocationBarView.minimumSegmentWidth, "Tiny slice stays visible")
        XCTAssertEqual(rects[1].minX, rects[0].maxX + gap, accuracy: 0.001)
        XCTAssertEqual(rects[2].minX, rects[1].maxX + gap, accuracy: 0.001)
        XCTAssertEqual(rects[2].maxX, rect.maxX, accuracy: 0.001, "Segments plus gaps span the full width")
        XCTAssertEqual(rects[1].width, 80, accuracy: 0.001, "Only the widest slice gives up room")
        XCTAssertEqual(PortfolioAllocationBarView.segmentRects(percents: [100], in: rect), [rect])
        XCTAssertTrue(PortfolioAllocationBarView.segmentRects(percents: [], in: rect).isEmpty)
    }

    func testCellExposesBarSummaryRowsAndInsightToVoiceOver() {
        let vm = PortfolioPresenter.allocationViewModel(slices: [
            AllocationSlice(name: "Technology", isCash: false, value: Decimal(string: "4210")!, percent: 42),
            AllocationSlice(name: "Cash", isCash: true, value: Decimal(string: "5790")!, percent: 58)
        ])
        let cell = PortfolioAllocationCell(frame: CGRect(x: 0, y: 0, width: 360, height: 220))
        cell.configure(with: vm)

        let elements = accessibleViews(in: cell.contentView)
        let bar = elements.first { $0.accessibilityIdentifier == "portfolio_allocation_bar" }
        XCTAssertEqual(bar?.accessibilityLabel, "Portfolio mix")
        XCTAssertEqual(bar?.accessibilityValue, "Technology 42 percent, Cash 58 percent")

        let rowLabels = elements
            .filter { $0.accessibilityIdentifier?.hasPrefix("portfolio_allocation_row_") == true }
            .compactMap(\.accessibilityLabel)
        XCTAssertEqual(rowLabels, ["Technology, 42 percent, $4,210.00", "Cash, 58 percent, $5,790.00"])

        let insight = allViews(in: cell.contentView)
            .first { $0.accessibilityIdentifier == "portfolio_allocation_insight" } as? UILabel
        XCTAssertEqual(insight?.text, vm.insightText)
        XCTAssertEqual(insight?.numberOfLines, 0, "Insight wraps at large text sizes")

        // Reconfiguring with fewer slices reuses and trims legend rows in place.
        cell.configure(with: PortfolioPresenter.allocationViewModel(slices: [
            AllocationSlice(name: "Cash", isCash: true, value: 10_000, percent: 100)
        ]))
        let remaining = accessibleViews(in: cell.contentView)
            .filter { $0.accessibilityIdentifier?.hasPrefix("portfolio_allocation_row_") == true }
        XCTAssertEqual(remaining.compactMap(\.accessibilityLabel), ["Cash, 100 percent, $10,000.00"])
    }

    func testDiversificationTermIsInTheGlossary() {
        let term = Glossary.term(.diversification)
        XCTAssertEqual(term.title, "Diversification")
        XCTAssertEqual(term.accessibilityLabel, "What is diversification?")
        XCTAssertTrue(term.definition.contains("sectors"))
    }

    private func accessibleViews(in root: UIView) -> [UIView] {
        allViews(in: root).filter(\.isAccessibilityElement)
    }

    /// Breadth-first, so siblings come back in on-screen order.
    private func allViews(in root: UIView) -> [UIView] {
        var result: [UIView] = []
        var queue = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            result.append(view)
            queue.append(contentsOf: view.subviews)
        }
        return result
    }
}
