<h1 align="center">Trading</h1>

<p align="center">
  <a href="https://github.com/maddoxk/ios-trading-app/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/maddoxk/ios-trading-app/ci.yml?branch=main&style=flat-square&label=iOS%20CI&color=2aa58a&labelColor=151a21" alt="iOS CI" />
  </a>
  <img src="https://img.shields.io/badge/iOS-17%2B%20Portrait-660033?style=flat-square&labelColor=151a21" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B%20UIKit-3a7a0d?style=flat-square&labelColor=151a21" alt="Swift 5.9+ UIKit" />
  <img src="https://img.shields.io/badge/Architecture-VIPER%20%2B%20RxSwift%206-151a21?style=flat-square&labelColor=0e1116" alt="VIPER + RxSwift 6" />
  <img src="https://img.shields.io/badge/Tests-331%20Passing-2aa58a?style=flat-square&labelColor=151a21" alt="331 Passing Tests" />
</p>

<p align="center">
  Native iPhone paper-trading application built in programmatic <strong>UIKit</strong> with <strong>VIPER</strong>, <strong>RxSwift 6</strong>, <strong>Core Graphics</strong>, <strong>Core Animation</strong>, <strong>Core Data</strong>, and a flat black-and-yellow theme.<br/>
  Zero backend, zero API keys, zero storyboards. Clone, press Run in Xcode 15+, and trade simulated equities against a $10,000 ledger within 30 seconds.
</p>

---

## Screen Flow

| Module | What the user sees | Interactions & UIKit craft | Source |
| --- | --- | --- | --- |
| **Welcome** | First launch only: three short pages explain that the starting balance (read from the account) is practice money with simulated prices, walk through a first trade (tap a stock, **Buy**, choose shares, hold to confirm), and point to the ⓘ explainers. Skip on every page; **Start Practicing** on the last | Full-screen over the tab bar; paging `UIScrollView` with a crossfade instead of a slide under Reduce Motion; every page scrolls at accessibility text sizes; VoiceOver reads only the visible page and lands on its title; page control reads "Page 2 of 3". "Seen" is stored by the injected `OnboardingPreferences` (`UserDefaults`), with `-skipOnboarding` / `-resetOnboarding` launch arguments for UI tests | [`Modules/Onboarding`](./TradingApp/Modules/Onboarding) |
| **Watchlist** | Live prices for 9 default tickers (`AAPL`–`AMD`), Core Graphics sparklines, `%` change pills | `UITableViewDiffableDataSource` updates visible cells without row reloads; `CABasicAnimation` 0.6 s price flash; swipe to remove; `+` `UISearchController` modal across 14 tickers; pull-to-refresh day reset | [`Modules/Watchlist`](./TradingApp/Modules/Watchlist) |
| **Stock Detail** | Hero price with rolling digits, `$` / `%` delta, candlestick chart, `1D / 1W / 1M` range picker, position card, and an **About** card: a plain-language note on what the company does and a "Price swings" meter (Calmer / Moderate / Bumpier, from the practice market's simulated volatility) with a ⓘ explainer | `RollingPriceLabel` (`CATransition` push per digit); Core Graphics `CandlestickChartView` with cached geometry & 100 ms RxSwift throttling; long-press crosshair scrubbing + `UISelectionFeedbackGenerator`; `PriceSwingMeterView` (3 segments, solid vs. outline so meaning never rests on color, one VoiceOver element "Price swings: Bumpier", Dynamic Type-scaled) | [`Modules/StockDetail`](./TradingApp/Modules/StockDetail) |
| **Trade Sheet** | Market order ticket, share quantity or a dollar amount ("Buy $50 of COST": a **Shares / Amount** toggle for market orders, a live "≈ 0.0546 shares at $914.22" estimate rounded down to 4 decimal places so the cost never goes over the amount, recomputed at the latest quote on confirm, and a receipt showing the real cost and the leftover), **Sell All** to close a position exactly, estimated total, buying power, owned shares or position value, inline error callout. Limit orders stay share-only | `UISheetPresentationController` with a custom detent fitted to the whole form (confirm button included) that re-fits as the estimate, errors or text size change, plus `.large()`; custom 4×3 `KeypadView`; `HoldConfirmButton` (`CAShapeLayer` progress ring + VoiceOver activation); `UIViewPropertyAnimator` spring fill confirmation | [`Modules/Trade`](./TradingApp/Modules/Trade) |
| **"What's this?" explainers** | An `info.circle` button beside trading terms (market vs. limit, buying power, estimated total, candlesticks, average cost, fractional shares, portfolio value, cash vs. buying power, total return, position gain/loss, realized vs. unrealized, starting balance, equal-weight comparison) opens a plain-language sheet with an example built from the user's own numbers | `Glossary` catalog in [`Shared/Glossary.swift`](./TradingApp/Shared/Glossary.swift); `AppInfoButton` (true 44×44 pt target, "What is …?" VoiceOver label); `GlossarySheetViewController` with a content-sized custom detent that grows with Dynamic Type and stacks over the Trade sheet without touching its keypad state | [`Shared/Components`](./TradingApp/Shared/Components) |
| **Portfolio** | Total value hero with a **Today** line ("Today ↗ Up $12.34 (+0.52%)", hidden while you only hold cash) and a labelled **Total return**, equity curve, cash, buying power, an **If you'd spread it evenly** card that shows your portfolio next to what the starting balance would be worth split equally across every practice-market stock on the account's start day (both values side by side, no ranking or up/down color), sector diversification breakdown with a plain-language insight, live positions that show **Today** and **Since you bought** as separate labelled figures, append-only order history where each sale says what it made or lost ("Made $40.00 (+10.00%)", "Lost $10.00 (-5.00%)", "Broke even"), and a "Realized from sales" total | `UICollectionViewCompositionalLayout`; `PortfolioLineChartView` (`strokeEnd` 0 → 1 draw-in animation); Core Graphics `PortfolioAllocationBarView` (throttled to 1 update/s, updated in place); tap position to inspect detail; empty-state callouts; equity curve restarts when the account is reset; realized gain/loss is derived by replaying the order ledger with `RealizedGainsCalculator` (same average-cost rounding as the stored positions, no Core Data change), shown with a direction glyph plus words so color is never the only cue, and read aloud in words by VoiceOver; today's change comes from `DayChangeCalculator` against the simulator's `dayStartedAt` (app launch or the last Watchlist pull-to-refresh, sent in the same emission as the day's opens), counting shares bought today from their fill price, with the ledger replay memoized so price ticks stay O(positions); the equal-weight reference comes from `EqualWeightCalculator` (pure `Decimal`, fractional shares, rounded to cents once) over start prices recorded in Core Data (`StartPrice`, model `ModelV2` with a lightweight migration) in the same save as account creation and every reset; accounts from before the migration get an honest empty state instead of a backfilled reference | [`Modules/Portfolio`](./TradingApp/Modules/Portfolio) |
| **Practice Account** | Gear button on Portfolio opens a sheet with the current starting balance and start date; pick $500, $1,000, $10,000 or $100,000 and start over. Positions, order history, open limit orders and the portfolio chart are erased; the watchlist and price alerts stay | Content-sized sheet detent (scrolls at accessibility sizes); option tiles that read "1,000 dollars, selected"; destructive `HoldConfirmButton` so a tap never resets, with a standard alert (Cancel default) for VoiceOver and Switch Control; inline error if the save fails; success toast, haptic and VoiceOver announcement | [`Modules/PracticeAccount`](./TradingApp/Modules/PracticeAccount) |
| **Store Recovery** | If the saved practice account can't be opened at launch, a calm full-screen state says so, that nothing has been deleted, and offers **Try again** or **Start a new practice account**. Starting new renames the old `.sqlite`, `-wal` and `-shm` files with an `.unopened-<UTC timestamp>` suffix in the same folder (never deleted) and opens a fresh account. If a rename fails, or the new store doesn't open, the originals are put back (anything the new store wrote is kept aside as `.failed-new-<timestamp>`), so **Try again** still opens the old account. If putting files back ever fails, a `.restore-failed` marker locks recovery out, in that launch and later ones, and the screen offers no actions, so a store is never opened apart from its write-ahead log | Shown instead of the tab bar: nothing that reads or writes the store (simulator, limit-order matcher, alert monitor, watchlist seed) is built until it opens, then the app is swapped in place. Destructive `HoldConfirmButton` plus a confirmation alert (Cancel default), the same alert for VoiceOver and Switch Control; title is a header and gets focus; scrolls at accessibility sizes; failures logged to `Logger` (category `persistence`) as step, domain and code only. `-simulateStoreLoadFailure` (debug) fails the first open of a throwaway store for UI tests | [`Modules/StoreRecovery`](./TradingApp/Modules/StoreRecovery) |

---

## Design

A clean, flat, black-and-yellow look: pure black surfaces, minimal outlines, pill buttons, and a single yellow accent. Colors, type, spacing and radii live in [`Theme.swift`](./TradingApp/App/Theme.swift); reusable primitives (`AppButton`, `AppPanelView`, `AppTagView`, `AppCalloutView`, `AppEmptyStateView`, `AppSectionHeaderView`, `AppInfoButton`, `GlossarySheetViewController`) live in [`Shared/Components`](./TradingApp/Shared/Components).


---

## Architecture & Data Flow

`SceneDelegate` first opens the store through [`StoreRecovery`](./TradingApp/Services/Persistence/StoreRecovery.swift); only when it opens does it construct one [`AppDependencies`](./TradingApp/App/AppDependencies.swift) container holding [`MarketSimulator`](./TradingApp/Services/Market/MarketSimulator.swift) and [`PortfolioRepository`](./TradingApp/Services/Persistence/PortfolioRepository.swift) and injects it into each module's `Builder.build(dependencies:)`. No singletons exist anywhere in the codebase.

```mermaid
%%{init: {'theme': 'base', 'themeVariables': { 'background': '#0e1116', 'primaryColor': '#151a21', 'primaryTextColor': '#f4f6f8', 'primaryBorderColor': '#2e3844', 'lineColor': '#9aa6b2', 'secondaryColor': '#1c232c', 'tertiaryColor': '#660033' }}}%%
flowchart TD
    Scene["SceneDelegate · AppDependencies"] --> W["Watchlist VIPER"]
    Scene --> P["Portfolio VIPER"]
    Scene -->|First launch| O["Onboarding VIPER"]
    W -->|Push| D["StockDetail VIPER"]
    P -->|Push| D
    D -->|Sheet| T["Trade VIPER"]

    W --> Sim["MarketSimulator · 500 ms GBM"]
    D --> Sim
    T --> Sim
    P --> Sim

    W --> Repo["PortfolioRepository · Core Data"]
    D --> Repo
    T --> Repo
    P --> Repo

    Sim --> Seed["SeededGenerator · SplitMix64"]
    Sim --> Agg["CandleAggregator · OHLC"]
    Repo --> Math["PortfolioMath · Decimal"]
    Repo --> Stack["PersistenceController · Model.xcdatamodeld"]
```

### Market Simulation

[`MarketSimulator`](./TradingApp/Services/Market/MarketSimulator.swift) drives all prices with a deterministic Geometric Brownian Motion model using an injected [`SeededGenerator`](./TradingApp/Services/Market/SeededGenerator.swift):

```math
S_{t+\Delta t} = S_t \exp\left(\left(\mu - \tfrac{1}{2}\sigma^2\right)\Delta t + \sigma \sqrt{\Delta t}\, Z\right)
```

- Ticks every `500 ms` across 14 equities, each with distinct drift ($\mu$) and volatility ($\sigma$).
- Seeds `1D`, `1W`, and `1M` historical OHLC series on launch via [`CandleAggregator`](./TradingApp/Services/Market/CandleAggregator.swift) so charts populate immediately.
- Publishes `prices` (`share(replay: 1)`), `quote(for:)` (`distinctUntilChanged`), and `candles(for:range:)` mapped to RxCocoa `Driver`s on the main thread.

### Core Data & Ledger Precision

All monetary calculations, average cost updates, and balance checks use Swift `Decimal` in [`PortfolioMath`](./TradingApp/Services/Persistence/PortfolioMath.swift) to avoid binary floating-point rounding drift.

| Entity | Attributes | Behavior |
| --- | --- | --- |
| `Account` | `cash`, `startingCash`, `createdAt` | Single row seeded at `$10,000.00` on first launch. "Start over" updates it in place with the chosen balance and a new `createdAt`. |
| `WatchlistItem` | `symbol` (unique), `sortIndex`, `addedAt` | Persists added, removed, and default tickers across launches. |
| `Position` | `symbol` (unique), `shares`, `avgCost`, `orders` | Weighted average cost updated on buys; deleted when shares reach `0`. |
| `Order` | `id`, `symbol`, `side`, `shares`, `price`, `filledAt` | Append-only ledger (`Nullify` delete rule retains history after full exit). |

---

## Project Layout

```text
ios-trading-app/
├── .github/workflows/ci.yml              # macOS-15 xcodebuild test pipeline
├── scripts/generate_pbxproj.py           # Deterministic Xcode project generator
├── TradingApp/
│   ├── App/                              # AppDelegate, SceneDelegate, AppDependencies, Theme
│   ├── Modules/
│   │   ├── Watchlist/                    # Protocols, Builder, Interactor, Presenter, Router, VC, AddVC, Cells/
│   │   ├── StockDetail/                  # Protocols, Builder, Interactor, Presenter, Router, VC, Chart, RollingPriceLabel
│   │   ├── Trade/                        # Protocols, Builder, Interactor, Presenter, Router, VC, Keypad, HoldConfirmButton
│   │   ├── Portfolio/                    # Protocols, Builder, Interactor, Presenter, Router, VC, LineChart, Cells/
│   │   ├── PracticeAccount/              # Protocols, Builder, Interactor, Presenter, Router, VC (code), OptionButton
│   │   ├── StoreRecovery/                # Protocols, Builder, Interactor, Presenter, Router, VC (code)
│   │   └── Onboarding/                   # Protocols, Builder, Interactor, Presenter, Router, VC (code), PageView
│   ├── Services/
│   │   ├── Market/                       # MarketModels, SeededGenerator, CandleAggregator, MarketSimulator
│   │   ├── Preferences/                  # OnboardingPreferences (UserDefaults behind a protocol)
│   │   └── Persistence/                  # Model.xcdatamodeld (Model → ModelV2), ManagedObjects, PersistenceController, StoreRecovery, PortfolioMath, AllocationCalculator, EqualWeightCalculator, Repository
│   └── Shared/                           # Formatters, Decimal+Helpers, UIView+Layout, Components/
├── TradingAppTests/                      # 314 XCTest + RxTest + in-memory Core Data unit tests
└── TradingAppUITests/                    # 17 end-to-end XCUITest flows
```

---

## Quick Start

1. Clone the repository:
   ```bash
   git clone https://github.com/maddoxk/ios-trading-app.git
   cd ios-trading-app
   ```
2. Open [`TradingApp.xcodeproj`](./TradingApp.xcodeproj) in **Xcode 15+** (Swift Package Manager resolves `RxSwift` 6 automatically).
3. Select any iPhone simulator (iOS 17+) and press **Cmd + R** to launch, or **Cmd + U** to run the full unit and UI test suites.

---

## Test Suite & CI

GitHub Actions ([`.github/workflows/ci.yml`](./.github/workflows/ci.yml)) builds and runs both test targets on `macos-15` for every push and pull request to `main`:

| Target | Suite | Coverage |
| --- | --- | --- |
| `TradingAppTests` | `SeededGeneratorTests`, `MarketSimulatorTests`, `CandleAggregatorTests` | Same-seed determinism, positive GBM bounds, OHLC bucket rollups and invariants, `dayStartedAt` set at launch and moved by `resetDay()` in the same emission as the new opens (`14 tests`) |
| `TradingAppTests` | `PortfolioMathTests`, `PortfolioRepositoryTests`, `FormattersAndDecimalTests` | `Decimal` weighted avg cost, equity/P&L, atomic Core Data trades & rollbacks on `/dev/null` store, account reset (kept watchlist and alerts, injected save failure rollback, limit fills racing a reset on the serial writer), one consistent ledger value per write (positions always match the orders and cash they arrive with), per-field streams that only emit when their field changes, in-memory repository parity, `sharesForAmount` rounding down with cost never above the amount across COST/NFLX/META-range prices, start prices recorded with a new account and replaced by a reset in the same save (checked per save) with every ledger value pairing an account with its own prices, kept on a failed reset, and matched by the in-memory repository (`29 tests`) |
| `TradingAppTests` | `EqualWeightCalculatorTests`, `ModelMigrationTests` | Equal-weight what-if: a hand-computed 14-stock example, unrounded fractional shares ($10,000 / 14 at $914.20 comes back as exactly $10,000.00), symbols with a missing or zero start or current price left out of the split, `nil` with nothing usable, a reset starting over; `ModelV2` is the compiled current version and only adds `StartPrice`, and a store written with the original model opens through `PersistenceController` with its account, position, linked orders, limit order, alert and watchlist intact, no start prices and the empty card, then records prices on the next reset (`8 tests`) |
| `TradingAppTests` | `Watchlist*Tests`, `StockDetail*Tests`, `Trade*Tests`, `Portfolio*Tests` | VIPER interactors & RxTest `TestScheduler` presenters with fake services, including the throttled diversification driver and bar geometry / VoiceOver checks, the equity curve restarting after a reset, and the `PracticeAccount*Tests` presenter and interactor with every string pinned, the reset staying "in progress" while the sheet dismisses, and realized gain/loss rows and summary with every string pinned, updating live after a market sell and a limit sell fill and clearing after a reset; dollar-amount orders (live estimate following the quote, shares recomputed at the latest quote on confirm, receipt leftover, every validation message, Sell All, mode switching and share-only limit orders) and a buy $50 / partial dollar sell / Sell All run on in-memory Core Data checked against `RealizedGainsCalculator`; the Stock Detail About view model for known tickers and a stock without a profile, and the info tap routing `.volatility`; the realized-gains replay running only when the order ledger changes (not on price ticks) with results matching a full replay, and the order row's gain/loss glyph rebuilding at a new text size; the Today line and row figures updating live, re-basing on a new day, hiding with no holdings and after a practice reset, a new buy counting from its fill price, the day replay running only when fills, holdings or the day change, and every Today, total and equity-curve event staying consistent through a buy, a partial sell and a sell-all on in-memory Core Data, the explainer using the largest holding, the labelled Total return read as one VoiceOver element, and the header and rows wrapping without truncation at the largest text size; the equal-weight card with both values on every event, following a reset, its empty and no-price states, a partial split never saying "all", the info tap routing `.equalWeightComparison` with a live example, every string pinned and `CopyGuard`-checked, read as one neutral VoiceOver element that stacks and wraps at the largest text size; watchlist-only edits pushing no new Portfolio snapshot (`98 tests`) |
| `TradingAppTests` | `RealizedGainsCalculatorTests` | Average-cost ledger replay: partial sells, full exits, rounded weighted averages, sell-all-then-rebuy, interleaved symbols, losses, break-even, empty ledger, newest-first input, zero average cost, and a replay of a real in-memory Core Data ledger (including a limit fill) that ends at every stored `Position.avgCost` (`14 tests`) |
| `TradingAppTests` | `DayChangeCalculatorTests` | Today's change: no holdings, held from before (day open), bought today (fill price, zero at the fill), held plus bought more (pooled like average cost), partial sells, sold out today (contributes nothing), sell-all-then-rebuy, several symbols, rounding the total once, zero-reference and missing-quote guards, newest-first vs. oldest-first input, and a day reset re-basing to zero (`16 tests`) |
| `TradingAppTests` | `StoreRecoveryTests`, `StoreRecoveryPresenterTests`, `StoreRecoveryInteractorTests` | A corrupt `Model.sqlite` reports a load error (no assert) and launches `storeUnavailable`, never a dependency graph; an injected loader failure touches no disk; **Try again** opens a fixed store on a fresh container with its data readable; starting new renames the store and any `-wal`/`-shm` to timestamped names with their bytes intact, detaches a partly added store first, and opens an empty store at the original URL; a failed rename creates no store and puts back what already moved, newest first (including a failure on the `-shm`); a timestamp collision never overwrites; a new store that fails to open is set aside and the originals come back byte for byte, with **Try again** opening the old $500 account; a failed put-back locks out every later call in that launch and the next (even if the marker can't be written); an in-memory store moves nothing; launch arguments pick the default, `/dev/null` or throwaway store; the presenter's busy, "Still couldn't open it." and start-new failure states, Start new only after the alert is confirmed (Cancel does nothing), the locked-out state with no actions, every string pinned and `CopyGuard`-checked (`30 tests`) |
| `TradingAppTests` | `AllocationCalculatorTests` | Sector aggregation, sorting with Cash last, avg-cost fallback, "Other" bucket, largest-remainder percents that always sum to 100, and every insight threshold (`18 tests`) |
| `TradingAppTests` | `Onboarding*Tests`, `OnboardingPreferencesTests` | Welcome defaults to unseen, "seen" persists across instances, `-skipOnboarding` / `-resetOnboarding`; starting cash formatted from the account (and updated after a reset); paging, clamping, a fast double tap on Next never skipping page 3, Skip from every page and Start finishing exactly once; every shown and spoken string pinned and checked for advice-free wording; the glyph on the leading edge in left-to-right and right-to-left layouts; a late Reduce Motion crossfade never pulls the user back a page (`22 tests`) |
| `TradingAppTests` | `ThemeContrastTests` | WCAG contrast of link text (`textLink`) and accent foregrounds (`accent`, the `AccentColor` system tint) at least 4.5:1 on every surface they sit on, and the `focusRing` at least 3:1 against its surfaces and the unfocused borders, in light and dark mode, with the ratios pinned (`10 tests`) |
| `TradingAppTests` | `CompanyProfilesTests` | A description for every ticker in the universe (and none extra), price swing band boundaries (0.2499 / 0.25 / 0.3999 / 0.40) and each of the 14 tickers' band, band titles, explainers, the volatility glossary entry and spoken labels pinned, "practice market" in every explainer, a shared `CopyGuard` banned-phrase check (normalized for case, curly apostrophes, hyphens and whitespace; stems like "guarantee*", "outperform*", "beat*", "safe(ly|r|st)", whole-word "win(s|ning|ners)" so "window" passes, "lose to", "ahead of", "behind") over every About card field for every ticker, the band copy and every glossary entry, self-tests for a screen's extra phrases (matched anywhere) and its allow list (which must name a real pattern), and the meter as one VoiceOver element with solid vs. outline segments at 3:1 contrast in light and dark that grow with Dynamic Type (`16 tests`) |
| `TradingAppTests` | `GlossaryTests` | Every `GlossaryKey` has a complete entry, live-number vs. fallback examples, descriptive-only copy, 44 pt info button, sheet content, fractional shares live example, and the shared `CopyGuard` check over examples built from sample accounts that are up, down and flat, including the Today's change and equal-weight comparison entries and their live examples (`18 tests`) |
| `TradingAppUITests` | `TradingAppUITests` | Launches with `-inMemoryPersistence -skipOnboarding`: buys 1 share via keypad + hold-to-confirm and verifies it in `Portfolio` (with the Today line, its explainer and the row's Today value) and its diversification card; opens every storyboard screen; checks a price alert shows the typed price; opens each "What's this?" explainer (including over the Trade sheet) and verifies the keypad state survives; buys and sells a share and checks the sale shows what it made or lost and the "Realized from sales" total; buys a share, starts over with $1,000 and checks the total and that the position is gone; with `-resetOnboarding`, pages through the welcome to **Start Practicing**, relaunches to confirm it stays dismissed, and skips it from the middle page; buys $50 of AAPL by amount (checking the spoken amount and estimate, the explainer keeping the amount, and limit orders being share-only) and finds a fractional position in Portfolio; checks the confirm button is fully on screen without scrolling in Amount mode and with an error, and that the form scrolls to it at the largest text size; finds the About card, "Price swings: Calmer" and the volatility explainer on Stock Detail, and scrolls to the card and still opens Buy at the largest text size; finds the equal-weight card on Portfolio with both values and opens its explainer; with `-simulateStoreLoadFailure`, finds the recovery screen with no tab bar, its content below the status bar, and opens the app with **Try again**, starts a new account only after the hold and the alert (Cancel first), and reaches both 44 pt actions at the largest text size (`17 tests`) |
