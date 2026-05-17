import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct OnboardingWeekdaySelectionTests {
    static func main() {
        let mondayOnly: Set<WorkWeekday> = [.monday]
        assertCondition(
            OnboardingWeekdaySelection.toggled(.monday, in: mondayOnly) == mondayOnly,
            "weekday selection should keep at least one selected day"
        )

        let weekdays: Set<WorkWeekday> = [.monday, .tuesday]
        assertCondition(
            OnboardingWeekdaySelection.toggled(.tuesday, in: weekdays) == [.monday],
            "selected weekday should be removable when more than one day remains"
        )
        assertCondition(
            OnboardingWeekdaySelection.toggled(.wednesday, in: weekdays) == [.monday, .tuesday, .wednesday],
            "unselected weekday should become selected"
        )

        print("OnboardingWeekdaySelectionTests passed")
    }
}
