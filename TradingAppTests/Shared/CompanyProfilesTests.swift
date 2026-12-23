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
            "Visa runs a payments network that lets shoppers pay by card and moves the money between the shopper's bank and the store's bank."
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

    func testCopyGuardNormalizesAndCatchesEveryFormOfAClaim() {
        let mustCatch: [(String, [String])] = [
            ("A safe bet that will rise.", ["safe(ly|r|st)?", "will rise"]),
            ("Risk-free RETURNS.", ["risk free", "returns"]),
            ("Gains are guaranteed.", ["guarantee\\w*"]),
            ("Guarantees", ["guarantee\\w*"]),
            ("We recommended it.", ["recommend\\w*"]),
            ("A profitable pick.", ["profit\\w*"]),
            ("It outperforms peers.", ["outperform\\w*"]),
            ("Invest safely.", ["safe(ly|r|st)?"]),
            ("The safest pick.", ["safe(ly|r|st)?"]),
            ("A risk free bet.", ["risk free"]),
            ("A risk\u{2011}free bet.", ["risk free"]),
            ("You can\u{2019}t lose.", ["can't lose"]),
            ("You  should buy.", ["you should\\w*"]),
            ("You\nshould buy.", ["you should\\w*"]),
            ("You shouldn't sell.", ["you should\\w*"]),
            ("You shouldn\u{2019}t sell.", ["you should\\w*"]),
            ("It beats the market.", ["beat\\w*"]),
            ("You beat the even split.", ["beat\\w*"]),
            ("A winning pick.", ["win(s|ning|ners?)?"]),
            ("Your portfolio wins.", ["win(s|ning|ners?)?"]),
            ("You'd lose to the split.", ["lose to"]),
            ("Losing to the market.", ["losing to"]),
            ("You're ahead of the split and behind the market.", ["ahead of", "behind"]),
            ("The best time to buy.", ["best"])
        ]
        for (text, expected) in mustCatch {
            XCTAssertEqual(CopyGuard.violations(in: text), expected, text)
        }
        XCTAssertEqual(CopyGuard.violations(in: "Bestow a safety net."), [])
        XCTAssertEqual(CopyGuard.violations(in: "Prices can rise or fall."), [])
        XCTAssertEqual(CopyGuard.violations(in: "A window of time. Twin rows. Close to the start."), [], "Whole words only")
        XCTAssertEqual(CopyGuard.normalize(" You\u{2019}re  RISK\u{2014}free\n"), "you're risk free")
    }

    func testCopyGuardScreenExtrasMatchAnywhereAndAllowingDropsOnlyThatPattern() {
        XCTAssertEqual(CopyGuard.violations(in: "You earned it.", alsoBanning: ["earn"]), ["earn"])
        XCTAssertEqual(CopyGuard.violations(in: "The largest, best pick.", allowing: ["largest"]), ["best"])
        XCTAssertEqual(CopyGuard.violations(in: "The largest, best pick."), ["best", "largest"])
        // Onboarding's extras keep the reach of its old substring checks.
        XCTAssertEqual(CopyGuard.violations(in: "An unprofitable year.", alsoBanning: CopyGuard.onboardingExtras), ["profit"])
        XCTAssertEqual(CopyGuard.violations(in: "Not an unsafe investment.", alsoBanning: CopyGuard.onboardingExtras), ["safe investment"])
        XCTAssertEqual(CopyGuard.violations(in: "You shouldn't sell.", alsoBanning: CopyGuard.onboardingExtras), ["you should\\w*"])
        XCTAssertEqual(CopyGuard.violations(in: "Learn at your pace.", alsoBanning: ["earn"]), ["earn"], "Extras match inside words")
    }

    func testCopyGuardAllowingSomethingThatIsNotACorePatternFails() {
        XCTExpectFailure("\"larg\" names no core pattern") {
            _ = CopyGuard.violations(in: "Your largest sector.", allowing: ["larg"])
        }
    }

    /// Everything the About card shows or speaks, for every ticker, plus the band copy and every
    /// glossary entry.
    func testNoAboutCardBandOrGlossaryCopyGivesAdviceOrClaimsPerformance() {
        var texts: [(String, String)] = [("caption", PriceSwingBand.caption)]
        for ticker in MarketUniverse.allTickers {
            guard let about = StockDetailPresenter.makeAboutViewModel(for: ticker) else {
                XCTFail("\(ticker.symbol) has no About card")
                continue
            }
            texts += [
                ("\(ticker.symbol) title", about.title),
                ("\(ticker.symbol) description", about.description),
                ("\(ticker.symbol) band", about.bandTitle),
                ("\(ticker.symbol) explainer", about.explainer),
                ("\(ticker.symbol) spoken", about.accessibilityLabel)
            ]
        }
        for band in PriceSwingBand.allCases {
            texts += [("\(band) title", band.title), ("\(band) explainer", band.explainer), ("\(band) spoken", band.accessibilityLabel)]
        }
        for term in Glossary.allTerms {
            texts.append(("glossary \(term.key)", [term.title, term.spokenName, term.definition, term.fallbackExample].joined(separator: " ")))
        }
        for (name, text) in texts {
            XCTAssertEqual(CopyGuard.violations(in: text), [], "\(name): \(text)")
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
