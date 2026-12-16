# Storyboards Implementation Plan

**Goal:** Move the six screens' view hierarchy and constraints into per-module storyboards.
**Spec:** `docs/superpowers/specs/2026-12-15-storyboards-design.md`
**Execution:** inline, in one session (user approved through merge).

## Global constraints
- iOS 17.0; UIKit; presenters injected via `instantiateViewController(identifier:creator:)`.
- Storyboard identifier == view controller class name. `customModule="TradingApp"`.
- Theme colors/fonts applied in code. Accessibility identifiers unchanged. No presenter/interactor/service changes.

## Review focus
- A disconnected outlet crashes only when its screen opens: every screen must be opened by a UI test.
- Sheet detents on SE: confirm/submit buttons must remain reachable.
- Largest text size must be no worse than main.
- Views that main shows/hides dynamically (empty states, limit price row, success state, sell hint) must still toggle.
- Price Alert on SE: typed price must be visible (UI test asserts it is hittable).

## Tasks
- [ ] 1. Generator picks up `.storyboard`; add `LaunchScreen.storyboard`; `UILaunchStoryboardName`.
- [ ] 2. `Watchlist.storyboard`: Watchlist + Add Ticker.
- [ ] 3. `Portfolio.storyboard`.
- [ ] 4. `StockDetail.storyboard`: Stock Detail.
- [ ] 5. Price Alert into `StockDetail.storyboard`; failing UI test for visible target price first, then the fix.
- [ ] 6. `Trade.storyboard`.

Each task: build, unit + UI tests green, screenshot vs main, commit.
