import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ScreenLockResetPolicyTests {
    static func main() {
        assertCondition(
            !ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 9.9,
                resetEnabled: true,
                isManuallyPaused: false
            ),
            "unlocking before 10 seconds should not reset the timer"
        )
        assertCondition(
            ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 10,
                resetEnabled: true,
                isManuallyPaused: false
            ),
            "unlocking after 10 seconds should reset the timer"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                resetEnabled: false,
                isManuallyPaused: false
            ),
            "disabled screen-lock reset should not reset the timer"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                resetEnabled: true,
                isManuallyPaused: true
            ),
            "manual pause should not be overridden by screen unlock"
        )

        print("ScreenLockResetPolicyTests passed")
    }
}
