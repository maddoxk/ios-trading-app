# Move screens to storyboards

## Intent
Make the project look and work like a conventional UIKit app: screens can be opened and edited in Interface Builder.

## Goals
- `LaunchScreen.storyboard`, replacing the `UILaunchScreen` color entry (same background color).
- One storyboard per module, in that module's folder:
  - `Watchlist.storyboard`: Watchlist, Add Ticker
  - `StockDetail.storyboard`: Stock Detail, Price Alert
  - `Trade.storyboard`: Trade sheet
  - `Portfolio.storyboard`: Portfolio
- View hierarchy and constraints live in the storyboard, wired with `@IBOutlet` / `@IBAction`.

## Non-goals
- No redesign. Screens should look the same as on main, except the price alert fix below.
- No changes to presenters, interactors, services or persistence.
- Table cells, charts, sparklines and other custom-drawn views stay in code.
- The other findings from the design review are separate work.

## Approaches
- **A. Storyboard per module (chosen).** Real IB screens, VIPER routers unchanged. Larger refactor.
- **B. One Main.storyboard with segues.** Classic canvas, but segues replace most routers and merges are painful.
- **C. Tab/nav shell only.** Cheap, but the screens themselves would be blank in IB.

## How
- Builders create controllers with `instantiateViewController(identifier:creator:)`, so presenters are still injected through the initializer.
- `SceneDelegate` keeps building the tab bar in code.
- Theme colors, scaled fonts and trait-dependent styling stay in `Theme` and are applied to outlets in code, so there is one source of truth. IB will show correct layout but approximate colors and fonts.
- Existing accessibility identifiers and labels are preserved.
- `scripts/generate_pbxproj.py` learns to add `.storyboard` files to the app's resources.
- Price Alert is rebuilt so the typed price is visible on an iPhone SE.

## Order
One commit per step, app working after each:
1. Project generator + launch screen
2. Watchlist and Add Ticker
3. Portfolio
4. Stock Detail
5. Price Alert, including the clipping fix
6. Trade (largest, 511 lines)

## Verification
- Unit tests and the existing buy-a-share UI test pass after each step.
- Screenshots of each screen compared with main on iPhone SE and Pro Max, light and dark.
- `ibtool` reports no storyboard errors or constraint conflicts.

## Delivery
Branch `feat/storyboards`, opened as a PR for review. Nothing merged or pushed to main without asking. Commits authored as maddoxk, no Claude co-author line.
