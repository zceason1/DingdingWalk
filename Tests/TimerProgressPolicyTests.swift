import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct TimerProgressPolicyTests {
    static func main() {
        assertCondition(
            TimerProgressPolicy.shouldAdvanceTimer(in: .counting, isUserActive: false),
            "work countdown should continue during no-operation idle periods"
        )
        assertCondition(
            TimerProgressPolicy.shouldAdvanceTimer(in: .waiting, isUserActive: false),
            "snooze countdown should continue during no-operation idle periods"
        )
        assertCondition(
            TimerProgressPolicy.shouldAdvanceTimer(in: .postLimit, isUserActive: false),
            "post-limit countdown should continue during no-operation idle periods"
        )
        assertCondition(
            !TimerProgressPolicy.shouldAdvanceTimer(in: .breaking, isUserActive: true),
            "break countdown should pause while the user is still operating the computer"
        )
        assertCondition(
            TimerProgressPolicy.shouldAdvanceTimer(in: .breaking, isUserActive: false),
            "break countdown should advance while the user is away"
        )

        print("TimerProgressPolicyTests passed")
    }
}
