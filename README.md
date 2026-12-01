<p align="center">
  <img src="./docs/assets/meridian-hero.svg" alt="Meridian Trade — Native UIKit Paper-Trading Console" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/maddoxk/ios-trading-app/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/maddoxk/ios-trading-app/ci.yml?branch=main&style=flat-square&label=iOS%20CI&color=2aa58a&labelColor=151a21" alt="iOS CI" />
  </a>
  <img src="https://img.shields.io/badge/iOS-17%2B%20Portrait-660033?style=flat-square&labelColor=151a21" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B%20UIKit-3a7a0d?style=flat-square&labelColor=151a21" alt="Swift 5.9+ UIKit" />
  <img src="https://img.shields.io/badge/Architecture-VIPER%20%2B%20RxSwift%206-151a21?style=flat-square&labelColor=0e1116" alt="VIPER + RxSwift 6" />
  <img src="https://img.shields.io/badge/Tests-38%20Passing-2aa58a?style=flat-square&labelColor=151a21" alt="38 Passing Tests" />
</p>

<p align="center">
  Native iPhone paper-trading application built in programmatic <strong>UIKit</strong> with <strong>VIPER</strong>, <strong>RxSwift 6</strong>, <strong>Core Graphics</strong>, <strong>Core Animation</strong>, <strong>Core Data</strong>, and the <strong>Meridian Design System</strong>.<br/>
  Zero backend, zero API keys, zero storyboards. Clone, press Run in Xcode 15+, and trade simulated equities against a $10,000 ledger within 30 seconds.
</p>

---

## Screen Flow

<p align="center">
  <img src="./docs/assets/meridian-screens.svg" alt="Watchlist, Stock Detail, Trade Sheet, and Portfolio screens in Meridian Dark Theme" width="100%" />
</p>

| Module | What the user sees | Interactions & UIKit craft | Source |
| --- | --- | --- | --- |
| **Watchlist** | Live prices for 9 default tickers (`AAPL`–`AMD`), Core Graphics sparklines, `%` change pills | `UITableViewDiffableDataSource` updates visible cells without row reloads; `CABasicAnimation` 0.6 s price flash; swipe to remove; `+` `UISearchController` modal across 14 tickers; pull-to-refresh day reset | [`Modules/Watchlist`](./TradingApp/Modules/Watchlist) |
| **Stock Detail** | Hero price with rolling digits, `$` / `%` delta, candlestick chart, `1D / 1W / 1M` range picker, position card | `RollingPriceLabel` (`CATransition` push per digit); Core Graphics `CandlestickChartView` with cached geometry & 100 ms RxSwift throttling; long-press crosshair scrubbing + `UISelectionFeedbackGenerator` | [`Modules/StockDetail`](./TradingApp/Modules/StockDetail) |
| **Trade Sheet** | Market order ticket, share quantity, estimated total, buying power or owned shares, inline error callout | `UISheetPresentationController` (`.medium()` / `.large()`); custom 4×3 `KeypadView`; `HoldConfirmButton` (`CAShapeLayer` progress ring + VoiceOver activation); `UIViewPropertyAnimator` spring fill confirmation | [`Modules/Trade`](./TradingApp/Modules/Trade) |
| **Portfolio** | Total value hero, equity curve, cash, buying power, live positions, append-only order history | `UICollectionViewCompositionalLayout`; `PortfolioLineChartView` (`strokeEnd` 0 → 1 draw-in animation); tap position to inspect detail; Meridian empty-state callouts | [`Modules/Portfolio`](./TradingApp/Modules/Portfolio) |

---

## Meridian Design System

Every surface, border, label, status pill, callout, and chart color maps to semantic tokens from [`Meridian Design System/`](./Meridian%20Design%20System/README.md) inside [`Theme.swift`](./TradingApp/App/Theme.swift)—zero raw hex values inside feature views.

<p align="center">
  <img src="./docs/assets/meridian-tokens.svg" alt="Meridian Design System Semantic Tokens and Contrast Audit" width="100%" />
</p>

| Rule | Implementation in `TradingApp` |
| --- | --- |
| **Semantic tokens & themes** | Dynamic `UIColor` pairs for Dark and Light mode (`surfaceGround`, `surfacePanel`, `surfaceRaised`, `surfaceField`, `surfaceChrome`, `surfaceTooltip`) with `registerForTraitChanges` updating `CALayer` borders live. |
| **4 px grid & geometry** | `Theme.Space` (`4, 8, 12, 16, 24, 32`) and near-square `Theme.Radius` (`2px` controls/tags, `4px` panels, `6px` dialogs) with 1 pt `borderDefault` separation instead of drop shadows. |
| **Typography & Dynamic Type** | `Theme.Font` scales interface text and tabular monospaced figures (`data`, `dataStrong`, `priceHero`) via `UIFontMetrics` with `adjustsFontForContentSizeCategory = true`. |
| **Accessibility** | Color never carries meaning alone (`+` / `-` signs, `BUY` / `SELL` tags, descriptive disabled-button reasons, spoken VoiceOver price strings, and chart summary labels). |
| **Reusable primitives** | [`MeridianButton`](./TradingApp/Shared/MeridianComponents/MeridianButton.swift), [`MeridianPanelView`](./TradingApp/Shared/MeridianComponents/MeridianPanelView.swift), [`MeridianTagView`](./TradingApp/Shared/MeridianComponents/MeridianTagView.swift), [`MeridianCalloutView`](./TradingApp/Shared/MeridianComponents/MeridianCalloutView.swift), [`MeridianEmptyStateView`](./TradingApp/Shared/MeridianComponents/MeridianEmptyStateView.swift), [`MeridianSectionHeaderView`](./TradingApp/Shared/MeridianComponents/MeridianSectionHeaderView.swift). |

---

## Architecture & Data Flow

`SceneDelegate` constructs one [`AppDependencies`](./TradingApp/App/AppDependencies.swift) container holding [`MarketSimulator`](./TradingApp/Services/Market/MarketSimulator.swift) and [`PortfolioRepository`](./TradingApp/Services/Persistence/PortfolioRepository.swift) and injects it into each module's `Builder.build(dependencies:)`. No singletons exist anywhere in the codebase.

```mermaid
%%{init: {'theme': 'base', 'themeVariables': { 'background': '#0e1116', 'primaryColor': '#151a21', 'primaryTextColor': '#f4f6f8', 'primaryBorderColor': '#2e3844', 'lineColor': '#9aa6b2', 'secondaryColor': '#1c232c', 'tertiaryColor': '#660033' }}}%%
flowchart TD
    Scene["SceneDelegate · AppDependencies"] --> W["Watchlist VIPER"]
    Scene --> P["Portfolio VIPER"]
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
| `Account` | `cash`, `startingCash`, `createdAt` | Single row seeded at `$10,000.00` on first launch. |
| `WatchlistItem` | `symbol` (unique), `sortIndex`, `addedAt` | Persists added, removed, and default tickers across launches. |
| `Position` | `symbol` (unique), `shares`, `avgCost`, `orders` | Weighted average cost updated on buys; deleted when shares reach `0`. |
| `Order` | `id`, `symbol`, `side`, `shares`, `price`, `filledAt` | Append-only ledger (`Nullify` delete rule retains history after full exit). |

---

## Project Layout

```text
ios-trading-app/
├── .github/workflows/ci.yml              # macOS-15 xcodebuild test pipeline
├── Meridian Design System/               # Token specs, component docs, contrast audit
├── docs/assets/                          # Meridian README visual assets
├── scripts/generate_pbxproj.py           # Deterministic Xcode project generator
├── TradingApp/
│   ├── App/                              # AppDelegate, SceneDelegate, AppDependencies, Theme
│   ├── Modules/
│   │   ├── Watchlist/                    # Protocols, Builder, Interactor, Presenter, Router, VC, AddVC, Cells/
│   │   ├── StockDetail/                  # Protocols, Builder, Interactor, Presenter, Router, VC, Chart, RollingPriceLabel
│   │   ├── Trade/                        # Protocols, Builder, Interactor, Presenter, Router, VC, Keypad, HoldConfirmButton
│   │   └── Portfolio/                    # Protocols, Builder, Interactor, Presenter, Router, VC, LineChart, Cells/
│   ├── Services/
│   │   ├── Market/                       # MarketModels, SeededGenerator, CandleAggregator, MarketSimulator
│   │   └── Persistence/                  # Model.xcdatamodeld, ManagedObjects, PersistenceController, PortfolioMath, Repository
│   └── Shared/                           # Formatters, Decimal+Helpers, UIView+Layout, MeridianComponents/
├── TradingAppTests/                      # 37 XCTest + RxTest + in-memory Core Data unit tests
└── TradingAppUITests/                    # End-to-end XCUITest smoke test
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
| `TradingAppTests` | `SeededGeneratorTests`, `MarketSimulatorTests`, `CandleAggregatorTests` | Same-seed determinism, positive GBM bounds, OHLC bucket rollups and invariants (`12 tests`) |
| `TradingAppTests` | `PortfolioMathTests`, `PortfolioRepositoryTests`, `FormattersAndDecimalTests` | `Decimal` weighted avg cost, equity/P&L, atomic Core Data trades & rollbacks on `/dev/null` store (`11 tests`) |
| `TradingAppTests` | `Watchlist*Tests`, `StockDetail*Tests`, `Trade*Tests`, `Portfolio*Tests` | VIPER interactors & RxTest `TestScheduler` presenters with fake services (`14 tests`) |
| `TradingAppUITests` | `TradingAppUITests` | Launches with `-inMemoryPersistence`, opens `AAPL`, buys 1 share via keypad + hold-to-confirm, verifies position in `Portfolio` (`1 test`) |
