import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct SettingsExpansionPolicyTests {
    static func main() {
        assertCondition(
            !SettingsExpansionPolicy.shouldCollapseQuietWeekdayPicker(after: .weekdaySelectionSaved),
            "weekday selection should keep the quiet weekday picker expanded"
        )

        assertCondition(
            SettingsExpansionPolicy.shouldCollapseQuietWeekdayPicker(after: .tabChanged),
            "switching settings tabs should collapse the quiet weekday picker"
        )

        assertCondition(
            SettingsExpansionPolicy.shouldCollapseQuietWeekdayPicker(after: .windowClosed),
            "closing settings should collapse the quiet weekday picker"
        )

        print("SettingsExpansionPolicyTests passed")
    }
}
