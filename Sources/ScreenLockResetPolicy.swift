import Foundation

enum ScreenLockResetPolicy {
    static let minimumElapsedSeconds: TimeInterval = 10

    static func shouldResetTimer(
        elapsedSeconds: TimeInterval,
        behavior: ScreenLockBehavior,
        isManuallyPaused: Bool
    ) -> Bool {
        shouldResetTimer(
            elapsedSeconds: elapsedSeconds,
            resetEnabled: behavior.resetsWorkTimer,
            isManuallyPaused: isManuallyPaused
        )
    }

    static func shouldResetTimer(
        elapsedSeconds: TimeInterval,
        resetEnabled: Bool,
        isManuallyPaused: Bool
    ) -> Bool {
        resetEnabled && !isManuallyPaused && elapsedSeconds >= minimumElapsedSeconds
    }

    static func shouldCountLockedTimeAsBreak(
        elapsedSeconds: TimeInterval,
        behavior: ScreenLockBehavior,
        phaseAtLock: BreakCyclePhase
    ) -> Bool {
        shouldCountLockedTimeAsBreak(
            elapsedSeconds: elapsedSeconds,
            countEnabled: behavior.countsLockedBreak,
            phaseAtLock: phaseAtLock
        )
    }

    static func shouldCountLockedTimeAsBreak(
        elapsedSeconds: TimeInterval,
        countEnabled: Bool,
        phaseAtLock: BreakCyclePhase
    ) -> Bool {
        countEnabled && phaseAtLock == .breaking && elapsedSeconds >= minimumElapsedSeconds
    }

    static func breakSecondsRemainingAfterUnlock(
        currentRemainingSeconds: Int,
        elapsedSeconds: TimeInterval
    ) -> Int {
        max(0, currentRemainingSeconds - Int(elapsedSeconds))
    }
}
