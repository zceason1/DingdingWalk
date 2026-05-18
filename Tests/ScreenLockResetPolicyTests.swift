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
        assertCondition(
            ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                behavior: .smart,
                isManuallyPaused: false
            ),
            "smart lock behavior should reset work timer after a long work-time lock"
        )
        assertCondition(
            ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                behavior: .smart,
                phaseAtLock: .breaking
            ),
            "smart lock behavior should count locked time as break after resting has started"
        )
        assertCondition(
            ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                behavior: .resetWorkOnly,
                isManuallyPaused: false
            ),
            "reset-work-only behavior should still reset work timer"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                behavior: .resetWorkOnly,
                phaseAtLock: .breaking
            ),
            "reset-work-only behavior should not count locked time as break"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                behavior: .countBreakOnly,
                isManuallyPaused: false
            ),
            "count-break-only behavior should not reset work timer"
        )
        assertCondition(
            ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                behavior: .countBreakOnly,
                phaseAtLock: .breaking
            ),
            "count-break-only behavior should count locked time during break"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldResetTimer(
                elapsedSeconds: 30,
                behavior: .off,
                isManuallyPaused: false
            ),
            "off lock behavior should not reset work timer"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                behavior: .off,
                phaseAtLock: .breaking
            ),
            "off lock behavior should not count locked time as break"
        )
        assertCondition(
            ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                countEnabled: true,
                phaseAtLock: .breaking
            ),
            "locked time should count as break only when the screen was locked during a break"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                countEnabled: true,
                phaseAtLock: .waiting
            ),
            "locked time should not count as break when the user has not started resting"
        )
        assertCondition(
            !ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
                elapsedSeconds: 30,
                countEnabled: false,
                phaseAtLock: .breaking
            ),
            "disabled break lock handling should not count locked time as break"
        )
        assertCondition(
            ScreenLockResetPolicy.breakSecondsRemainingAfterUnlock(
                currentRemainingSeconds: 60,
                elapsedSeconds: 25
            ) == 35,
            "locked time should reduce remaining break seconds"
        )
        assertCondition(
            ScreenLockResetPolicy.breakSecondsRemainingAfterUnlock(
                currentRemainingSeconds: 60,
                elapsedSeconds: 90
            ) == 0,
            "long enough locked time should complete the break"
        )

        print("ScreenLockResetPolicyTests passed")
    }
}
