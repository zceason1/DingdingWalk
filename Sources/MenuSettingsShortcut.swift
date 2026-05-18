import Foundation

enum MenuSettingsDestination {
    case general
    case reminder
    case workArrangement
}

enum MenuSettingsShortcut {
    case workDuration
    case snoozeDuration
    case retryCount
    case reminderPosition
    case displayScreen
    case fixedDisplayScreen
    case workdayMode

    var destination: MenuSettingsDestination {
        switch self {
        case .workDuration, .snoozeDuration:
            return .general
        case .retryCount, .reminderPosition, .displayScreen, .fixedDisplayScreen:
            return .reminder
        case .workdayMode:
            return .workArrangement
        }
    }

    var changesSettingImmediately: Bool {
        false
    }
}
