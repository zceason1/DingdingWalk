import Foundation

enum SettingsChangeImpact {
    case visualOnly
    case workDuration
    case breakDuration
    case workSchedule
}

enum SettingsChangePolicy {
    static func shouldPromptCountdownReset(
        for impact: SettingsChangeImpact,
        isSettingsWindowVisible: Bool
    ) -> Bool {
        guard isSettingsWindowVisible else { return false }
        return impact == .workDuration || impact == .breakDuration
    }
}
