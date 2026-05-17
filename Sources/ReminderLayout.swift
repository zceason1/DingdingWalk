import CoreGraphics
import Foundation

enum ReminderStyle: String {
    case center
    case topRight
}

enum ScreenSelectionMode: String {
    case followMouse
    case fixedScreen
}

enum ReminderLayout {
    private static let rightMargin: CGFloat = 24
    private static let topMargin: CGFloat = 24

    static func frame(in visibleFrame: CGRect, windowSize: CGSize, style: ReminderStyle) -> CGRect {
        switch style {
        case .center:
            return CGRect(
                x: visibleFrame.origin.x + (visibleFrame.width - windowSize.width) / 2,
                y: visibleFrame.origin.y + (visibleFrame.height - windowSize.height) / 2,
                width: windowSize.width,
                height: windowSize.height
            )
        case .topRight:
            return CGRect(
                x: visibleFrame.maxX - windowSize.width - rightMargin,
                y: visibleFrame.maxY - windowSize.height - topMargin,
                width: windowSize.width,
                height: windowSize.height
            )
        }
    }
}
