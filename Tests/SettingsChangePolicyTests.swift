import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct SettingsChangePolicyTests {
    static func main() {
        assertCondition(
            SettingsChangePolicy.shouldPromptCountdownReset(
                for: .workDuration,
                isSettingsWindowVisible: true
            ),
            "work duration changes should prompt while settings window is visible"
        )

        assertCondition(
            SettingsChangePolicy.shouldPromptCountdownReset(
                for: .breakDuration,
                isSettingsWindowVisible: true
            ),
            "break duration changes should prompt while settings window is visible"
        )

        assertCondition(
            !SettingsChangePolicy.shouldPromptCountdownReset(
                for: .workSchedule,
                isSettingsWindowVisible: true
            ),
            "work schedule changes should save without countdown reset prompt"
        )

        assertCondition(
            !SettingsChangePolicy.shouldPromptCountdownReset(
                for: .visualOnly,
                isSettingsWindowVisible: true
            ),
            "visual-only settings should not prompt for countdown reset"
        )

        assertCondition(
            !SettingsChangePolicy.shouldPromptCountdownReset(
                for: .breakDuration,
                isSettingsWindowVisible: false
            ),
            "hidden settings window should not show a countdown reset prompt"
        )

        print("SettingsChangePolicyTests passed")
    }
}
