import UIKit
import XCTest
@testable import TradingApp

final class CompanyProfilesTests: XCTestCase {

    // MARK: - Descriptions

    func testEveryTickerInTheUniverseHasADescription() {
        for ticker in MarketUniverse.allTickers {
            let text = CompanyProfiles.description(for: ticker.symbol)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            XCTAssertFalse(text.isEmpty, "\(ticker.symbol) needs a description")
        }
        XCTAssertEqual(
            Set(CompanyProfiles.descriptions.keys),
            Set(MarketUniverse.allTickers.map(\.symbol)),
            "No descriptions for stocks that aren't in the practice market"
        )
        XCTAssertEqual(MarketUniverse.allTickers.count, 14)
    }

    func testDescriptionsAreShortAndEndInAFullStop() {
        for (symbol, text) in CompanyProfiles.descriptions {
            XCTAssertTrue(text.hasSuffix("."), symbol)
            let sentences = text.split(separator: ".", omittingEmptySubsequences: true)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            XCTAssertLessThanOrEqual(sentences.count, 2, "\(symbol) is 1 or 2 sentences")
            XCTAssertLessThanOrEqual(text.count, 180, "\(symbol) stays short")
        }
    }

    func testDescriptionsArePinned() {
        XCTAssertEqual(
            CompanyProfiles.description(for: "V"),
            "Visa runs a payments network that lets shoppers pay by card and moves the money between banks and stores."
        )
        XCTAssertEqual(
            CompanyProfiles.description(for: "AAPL"),
            "Apple designs and sells iPhones, Mac computers, iPads and other devices, plus software and services like the App Store and iCloud."
        )
        XCTAssertEqual(
            CompanyProfiles.description(for: "COST"),
            "Costco runs membership warehouse stores that sell groceries, household goods and more, often in bulk sizes."
        )
        XCTAssertNil(CompanyProfiles.description(for: "ZZZZ"))
    }

    // MARK: - Price swing bands

    func testBandBoundaries() {
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 0), .calmer)
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 0.2499), .calmer)
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 0.25), .moderate)
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 0.3999), .moderate)
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 0.40), .bumpier)
        XCTAssertEqual(PriceSwingBand.band(forAnnualVolatility: 1.5), .bumpier)
        XCTAssertEqual(PriceSwingBand.moderateThreshold, 0.25)
        XCTAssertEqual(PriceSwingBand.bumpierThreshold, 0.40)
    }

    func testEveryTickerMapsToItsDocumentedBand() {
        let expected: [String: PriceSwingBand] = [
            "V": .calmer, "COST": .calmer, "JPM": .calmer, "MSFT": .calmer, "AAPL": .calmer,
            "GOOGL": .moderate, "AMZN": .moderate, "DIS": .moderate, "NFLX": .moderate, "META": .moderate, "UBER": .moderate,
            "AMD": .bumpier, "NVDA": .bumpier, "TSLA": .bumpier
        ]
        XCTAssertEqual(Set(expected.keys), Set(MarketUniverse.allTickers.map(\.symbol)))
        for ticker in MarketUniverse.allTickers {
            XCTAssertEqual(
                PriceSwingBand.band(forAnnualVolatility: ticker.annualVolatility),
                expected[ticker.symbol],
                "\(ticker.symbol) at \(ticker.annualVolatility)"
            )
        }
    }

    func testBandLevelsTitlesAndExplainersArePinned() {
        XCTAssertEqual(PriceSwingBand.allCases.map(\.level), [1, 2, 3])
        XCTAssertEqual(PriceSwingBand.levelCount, 3)
        XCTAssertEqual(PriceSwingBand.allCases.map(\.title), ["Calmer", "Moderate", "Bumpier"])
        XCTAssertEqual(PriceSwingBand.allCases.map(\.explainer), [
            "In this practice market, this price moves less day to day than most.",
            "In this practice market, this price moves a medium amount day to day.",
            "In this practice market, this price moves more day to day than most."
        ])
        XCTAssertEqual(PriceSwingBand.caption, "Price swings")
        XCTAssertEqual(PriceSwingBand.allCases.map(\.accessibilityLabel), [
            "Price swings: Calmer", "Price swings: Moderate", "Price swings: Bumpier"
        ])
    }

    // MARK: - Glossary

    func testVolatilityGlossaryEntryIsPinned() {
        let term = Glossary.term(.volatility)
        XCTAssertEqual(GlossaryKey.volatility.rawValue, "volatility")
        XCTAssertEqual(GlossaryKey.volatility.accessibilityIdentifier, "info_volatility")
        XCTAssertEqual(term.title, "Volatility (price swings)")
        XCTAssertEqual(term.accessibilityLabel, "What is volatility?")
        XCTAssertEqual(
            term.definition,
            "How much a price tends to move up and down. Bigger swings mean bigger possible gains and bigger possible losses. The Calmer, Moderate and Bumpier labels come from this practice market's simulated settings, not real-world data."
        )
        XCTAssertEqual(
            term.example(context: GlossaryExampleContext(symbol: "TSLA", lastPrice: Decimal(250))),
            "Two stocks both start the day at $100.00. A calmer one might end it near $99.00 or $101.00, while a bumpier one might end it near $97.00 or $103.00."
        )
    }

    func testBandAndGlossaryCopySayItIsThePracticeMarket() {
        for band in PriceSwingBand.allCases {
            XCTAssertTrue(band.explainer.contains("practice market"), band.title)
        }
        XCTAssertTrue(Glossary.term(.volatility).definition.contains("practice market"))
        XCTAssertTrue(Glossary.term(.volatility).definition.contains("not real-world data"))
    }

    // MARK: - Copy stays descriptive

    /// Advice, promises and performance claims. Matched as whole words so "best" doesn't trip on
    /// a word that merely contains it.
    static let bannedPhrases = [
        "you should", "recommend", "guarantee", "safe", "safer", "safest", "risk-free", "best",
        "will rise", "will fall", "profit", "profits", "returns", "outperform", "beat the market",
        "can't lose", "sure thing", "largest", "biggest", "leading", "recently", "this year"
    ]

    static func bannedPhrases(in text: String) -> [String] {
        let lowered = text.lowercased()
        return bannedPhrases.filter { phrase in
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b"
            return lowered.range(of: pattern, options: .regularExpression) != nil
        }
    }

    func testBannedPhraseMatcherCatchesWholeWordsOnly() {
        XCTAssertEqual(Self.bannedPhrases(in: "A safe bet that will rise."), ["safe", "will rise"])
        XCTAssertEqual(Self.bannedPhrases(in: "Risk-free RETURNS."), ["risk-free", "returns"])
        XCTAssertEqual(Self.bannedPhrases(in: "Bestow a safety net."), [])
    }

    func testNoDescriptionBandOrGlossaryCopyGivesAdviceOrClaimsPerformance() {
        var texts: [(String, String)] = CompanyProfiles.descriptions.map { ($0.key, $0.value) }
        for band in PriceSwingBand.allCases {
            texts.append(("\(band) title", band.title))
            texts.append(("\(band) explainer", band.explainer))
        }
        for term in Glossary.allTerms {
            texts.append(("glossary \(term.key)", [term.title, term.definition, term.fallbackExample].joined(separator: " ")))
        }
        for (name, text) in texts {
            XCTAssertEqual(Self.bannedPhrases(in: text), [], "\(name): \(text)")
        }
    }

    // MARK: - Meter view

    private func makeMeter(_ band: PriceSwingBand, style: UIUserInterfaceStyle = .light) -> PriceSwingMeterView {
        let meter = PriceSwingMeterView()
        meter.overrideUserInterfaceStyle = style
        meter.configure(level: band.level, title: band.title, accessibilityLabel: band.accessibilityLabel)
        return meter
    }

    func testMeterIsOneAccessibilityElementThatReadsTheBand() {
        let meter = makeMeter(.bumpier)
        XCTAssertTrue(meter.isAccessibilityElement)
        XCTAssertEqual(meter.accessibilityLabel, "Price swings: Bumpier")
        XCTAssertTrue(meter.accessibilityTraits.contains(.staticText))
        XCTAssertEqual(meter.bandLabel.text, "Bumpier")
        XCTAssertEqual(meter.segments.count, 3)
        XCTAssertTrue(meter.segments.allSatisfy { !$0.isAccessibilityElement })
    }

    func testFilledAndEmptySegmentsDifferInMoreThanHue() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let accentHex = ThemeContrastTests.hex(Theme.Color.accent.resolvedColor(with: light))
        for band in PriceSwingBand.allCases {
            let meter = makeMeter(band)
            XCTAssertEqual(meter.filledCount, band.level)
            for (index, segment) in meter.segments.enumerated() {
                if index < band.level {
                    XCTAssertEqual(segment.layer.borderWidth, 0, "\(band) segment \(index) is solid")
                    let fill = segment.backgroundColor?.resolvedColor(with: light)
                    XCTAssertEqual(fill.map(ThemeContrastTests.hex), accentHex)
                } else {
                    XCTAssertGreaterThan(segment.layer.borderWidth, 0, "\(band) segment \(index) is an outline")
                    XCTAssertEqual(segment.backgroundColor?.cgColor.alpha ?? 0, 0, "Empty segments have no fill")
                }
            }
        }
    }

    func testMeterColorsMeetNonTextContrastOnThePanelInBothModes() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let panel = Theme.Color.surfacePanel.resolvedColor(with: traits)
            let filled = ThemeContrastTests.contrastRatio(Theme.Color.accent.resolvedColor(with: traits), panel)
            let outline = ThemeContrastTests.contrastRatio(Theme.Color.textSecondary.resolvedColor(with: traits), panel)
            XCTAssertGreaterThanOrEqual(filled, 3, "accent segment in \(style.rawValue)")
            XCTAssertGreaterThanOrEqual(outline, 3, "outline segment in \(style.rawValue)")
        }
    }

    func testSegmentsGrowWithDynamicType() {
        func segmentWidth(_ category: UIContentSizeCategory) -> CGFloat {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
            window.traitOverrides.preferredContentSizeCategory = category
            let meter = makeMeter(.moderate)
            meter.frame = CGRect(x: 0, y: 0, width: 390, height: 120)
            window.addSubview(meter)
            window.isHidden = false
            defer { window.isHidden = true }
            meter.setNeedsLayout()
            meter.layoutIfNeeded()
            window.layoutIfNeeded()
            return meter.segments[0].bounds.width
        }
        let regular = segmentWidth(.large)
        let largest = segmentWidth(.accessibilityExtraExtraExtraLarge)
        XCTAssertEqual(regular, 18, accuracy: 0.5)
        XCTAssertGreaterThan(largest, regular * 1.5)
    }
}
