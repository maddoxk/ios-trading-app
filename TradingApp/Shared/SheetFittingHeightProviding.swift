import UIKit

/// A screen presented in a sheet that can report the height its content needs, so the presenter
/// can size a custom detent without knowing the screen's concrete type.
protocol SheetFittingHeightProviding: AnyObject {
    /// Height the content needs at the current width and text size, navigation bar included.
    func fittingSheetHeight() -> CGFloat
}
