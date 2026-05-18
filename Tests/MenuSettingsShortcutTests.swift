import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct MenuSettingsShortcutTests {
    static func main() {
        assertCondition(
            MenuSettingsShortcut.workDuration.destination == .general,
            "work duration menu item should open the timer/general settings page"
        )
        assertCondition(
            MenuSettingsShortcut.snoozeDuration.destination == .general,
            "snooze duration menu item should open the timer/general settings page"
        )
        assertCondition(
            MenuSettingsShortcut.retryCount.destination == .reminder,
            "retry count menu item should open the reminder settings page"
        )
        assertCondition(
            MenuSettingsShortcut.reminderPosition.destination == .reminder,
            "reminder position menu item should open the reminder settings page"
        )
        assertCondition(
            MenuSettingsShortcut.displayScreen.destination == .reminder,
            "display screen menu item should open the reminder settings page"
        )
        assertCondition(
            MenuSettingsShortcut.fixedDisplayScreen.destination == .reminder,
            "fixed display screen menu item should open the reminder settings page"
        )
        assertCondition(
            MenuSettingsShortcut.workdayMode.destination == .workArrangement,
            "workday mode menu item should open the work arrangement settings page"
        )
        assertCondition(
            !MenuSettingsShortcut.workdayMode.changesSettingImmediately,
            "workday mode menu item should only navigate and leave state changes to the settings page"
        )

        print("MenuSettingsShortcutTests passed")
    }
}
