# Meridian Trade — Native UIKit Paper-Trading App

[![iOS CI](https://github.com/maddoxk/ios-trading-app/actions/workflows/ci.yml/badge.svg)](https://github.com/maddoxk/ios-trading-app/actions/workflows/ci.yml)

Native iPhone paper-trading app built in programmatic **UIKit** (iOS 17+, portrait, Swift 5.9+, Xcode 15+) with **VIPER**, **RxSwift 6 / RxCocoa / RxRelay**, **Core Graphics**, **Core Animation**, **Core Data**, and the **Meridian Design System**.

Runs completely offline on a deterministic Geometric Brownian Motion (GBM) market simulator—no backend, no API keys, no real money. Clone, hit **Run** in Xcode, and trade simulated stocks with $10,000 starting cash within 30 seconds.

---

## Features

- **Watchlist**: Live 500 ms market feed for 9 default tickers (`AAPL`, `MSFT`, `NVDA`, `AMZN`, `GOOGL`, `META`, `TSLA`, `NFLX`, `AMD`) with Core Graphics sparklines, 0.6 s `CABasicAnimation` price-flash highlights, `%` change pills, swipe-to-remove, `+` search modal across the 14-ticker simulated universe, and pull-to-refresh day reset.
- **Stock Detail**: Custom Core Graphics `CandlestickChartView` (cached bar geometry, 4 horizontal grid lines, 5% vertical padding, 100 ms throttled redraws), `1D / 1W / 1M` range picker, `UILongPressGestureRecognizer` crosshair scrubbing with floating OHLC tooltip and `UISelectionFeedbackGenerator` haptics, `RollingPriceLabel` per-digit `CATransition` push animation, and live position summary card.
- **Trade Sheet**: `UISheetPresentationController` (`.medium()` / `.large()` detents) market order ticket with custom numeric `KeypadView`, buying-power and owned-shares validation, `HoldConfirmButton` (`CAShapeLayer` progress ring), and `UIViewPropertyAnimator` spring transition to an order-filled confirmation card.
- **Portfolio**: `UICollectionViewCompositionalLayout` with `PortfolioLineChartView` (`strokeEnd` draw-in animation), live total equity & P&L, cash & buying power, tap-to-inspect positions, and an append-only Core Data order history ledger.
- **Meridian Design System**: All surfaces, text, borders, status tags, callouts, buttons, 4 pt spacing grid, and Dark/Light adaptive colors map to semantic tokens defined in [`Meridian Design System/`](./Meridian%20Design%20System/README.md) and [`Theme.swift`](./TradingApp/App/Theme.swift). Dynamic Type (`UIFontMetrics`) and VoiceOver accessibility labels are supported across every screen.

---

## Architecture

Each screen is an isolated **VIPER** module wired via explicit `Builder.build(dependencies:)` and protocol boundaries. `SceneDelegate` creates a single `AppDependencies` composition root—zero singletons.

```mermaid
flowchart TD
    Scene["SceneDelegate (AppDependencies)"] --> Watchlist["Watchlist VIPER"]
    Scene --> Portfolio["Portfolio VIPER"]
    Watchlist -->|Push| Detail["StockDetail VIPER"]
    Portfolio -->|Push| Detail
    Detail -->|Sheet| Trade["Trade VIPER"]

    Watchlist --> Sim["MarketSimulator (GBM + SeededGenerator)"]
    Detail --> Sim
    Trade --> Sim
    Portfolio --> Sim

    Watchlist --> Repo["PortfolioRepository (Core Data)"]
    Detail --> Repo
    Trade --> Repo
    Portfolio --> Repo

    Sim --> Agg["CandleAggregator (OHLC)"]
    Repo --> Stack["PersistenceController (Model.xcdatamodeld)"]
```

### Folder Layout

```text
TradingApp/
  App/            AppDelegate, SceneDelegate, AppDependencies, Theme, Info.plist, Assets
  Modules/
    Watchlist/    Protocols, Builder, Interactor, Presenter, Router, ViewController, AddVC, Cells/
    StockDetail/  Protocols, Builder, Interactor, Presenter, Router, ViewController, CandlestickChartView, RollingPriceLabel
    Trade/        Protocols, Builder, Interactor, Presenter, Router, ViewController, KeypadView, HoldConfirmButton
    Portfolio/    Protocols, Builder, Interactor, Presenter, Router, ViewController, PortfolioLineChartView, Cells/
  Services/
    Market/       MarketModels, SeededGenerator, CandleAggregator, MarketSimulator
    Persistence/  Model.xcdatamodeld, ManagedObjects, PersistenceController, PortfolioMath, PortfolioRepository
  Shared/         Formatters, Decimal+Helpers, UIView+Layout, MeridianComponents/
TradingAppTests/  Unit tests (XCTest + RxTest + RxBlocking + in-memory Core Data)
TradingAppUITests/ End-to-end XCUITest smoke test
```

---

## Quick Start

1. Clone the repository:
   ```bash
   git clone https://github.com/maddoxk/ios-trading-app.git
   cd ios-trading-app
   ```
2. Open `TradingApp.xcodeproj` in **Xcode 15+** (SPM resolves `RxSwift` 6 automatically).
3. Select an iPhone simulator (iOS 17+) and press **Cmd + R** to run, or **Cmd + U** to run all unit and UI tests.

---

## Testing & CI

- **Market Simulation**: Fixed-seed determinism (`SeededGenerator`), positive GBM price bounds, `CandleAggregator` bucket rollups & OHLC invariants (`low <= open, close <= high`).
- **Ledger & Core Data**: `Decimal` `PortfolioMath` (weighted average cost, equity, P&L, validation) and atomic `PortfolioRepository` commits & rollbacks on an isolated in-memory Core Data SQLite store.
- **VIPER Modules**: Interactor & Presenter tests (`Watchlist`, `StockDetail`, `Trade`, `Portfolio`) using `RxTest` `TestScheduler` and fake services.
- **UI Smoke Test**: Launches with `-inMemoryPersistence`, opens `AAPL`, enters 1 share on the custom keypad, holds to confirm, and verifies the filled position appears in `Portfolio`.
- **GitHub Actions**: `.github/workflows/ci.yml` runs `xcodebuild test` on `macos-15` for every push and pull request to `main`.
