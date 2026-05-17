import Foundation

enum MenuSettingsDestination {
    case general
    case reminder
}

enum MenuSettingsShortcut {
    case workDuration
    case snoozeDuration
    case retryCount
    case reminderPosition
    case displayScreen
    case fixedDisplayScreen

    var destination: MenuSettingsDestination {
        switch self {
        case .workDuration, .snoozeDuration:
            return .general
        case .retryCount, .reminderPosition, .displayScreen, .fixedDisplayScreen:
            return .reminder
        }
    }
}
