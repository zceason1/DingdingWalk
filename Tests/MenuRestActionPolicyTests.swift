import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct MenuRestActionPolicyTests {
    static func main() {
        assertCondition(
            MenuRestActionPolicy.canStartRest(
                isPaused: false,
                appState: .counting,
                workScheduleState: .active(source: "test")
            ),
            "counting during active work should allow menu rest"
        )

        assertCondition(
            MenuRestActionPolicy.canStartRest(
                isPaused: false,
                appState: .waiting,
                workScheduleState: .active(source: "test")
            ),
            "waiting after temporary work should allow menu rest"
        )

        assertCondition(
            !MenuRestActionPolicy.canStartRest(
                isPaused: false,
                appState: .breaking,
                workScheduleState: .active(source: "test")
            ),
            "already breaking should not start another menu rest"
        )

        assertCondition(
            !MenuRestActionPolicy.canStartRest(
                isPaused: true,
                appState: .waiting,
                workScheduleState: .active(source: "test")
            ),
            "paused state should not allow menu rest"
        )

        assertCondition(
            !MenuRestActionPolicy.canStartRest(
                isPaused: false,
                appState: .waiting,
                workScheduleState: .quietHours(source: "test")
            ),
            "quiet hours should not allow menu rest"
        )

        print("MenuRestActionPolicyTests passed")
    }
}
