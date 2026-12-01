import XCTest
@testable import TradingApp

final class FormattersAndDecimalTests: XCTestCase {

    func testCurrencyAndSignedCurrencyFormatting() {
        XCTAssertEqual(Formatters.currency(Decimal(string: "189.4")!), "$189.40")
        XCTAssertEqual(Formatters.signedCurrency(Decimal(string: "12.5")!), "+$12.50")
        XCTAssertEqual(Formatters.signedCurrency(Decimal(string: "-3.1")!), "-$3.10")
        XCTAssertEqual(Formatters.signedCurrency(.zero), "$0.00")
    }

    func testPercentFormatting() {
        XCTAssertEqual(Formatters.percent(Decimal(string: "0.0142")!), "+1.42%")
        XCTAssertEqual(Formatters.percent(Decimal(string: "-0.0085")!), "-0.85%")
        XCTAssertEqual(Formatters.percent(.zero), "0.00%")
    }

    func testAccessibilityPriceDescription() {
        let label = Formatters.accessibilityPrice(
            name: "Apple Inc.",
            price: Decimal(string: "189.20")!,
            changePercentRatio: Decimal(string: "0.0124")!
        )
        XCTAssertEqual(label, "Apple Inc., 189 dollars 20 cents, up 1.24 percent")
    }

    func testDecimalRoundingMaintainsLedgerPrecision() {
        let raw = Decimal(string: "10.005")!
        XCTAssertEqual(raw.rounded(scale: 2), Decimal(string: "10.01")!)
        XCTAssertEqual(Decimal(string: "0.10")! + Decimal(string: "0.20")!, Decimal(string: "0.30")!)
    }
}
