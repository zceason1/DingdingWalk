import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct BreakCycleTests {
    static func main() {
        var cycle = BreakCycle()

        cycle.beginBreak(durationSeconds: 60)
        assertCondition(cycle.phase == .breaking, "manual rest should enter break phase")
        assertCondition(cycle.breakRemainingSeconds == 60, "break should start with full duration")
        assertCondition(cycle.breakSkipCount == 0, "break skip count should reset when a break starts")

        let firstSkip = cycle.registerBreakSkip(requiredClicks: 3)
        let secondSkip = cycle.registerBreakSkip(requiredClicks: 3)
        assertCondition(firstSkip == false && secondSkip == false, "first two skip clicks should not end the break")
        assertCondition(cycle.phase == .breaking, "break should remain active before the third skip click")
        assertCondition(cycle.breakSkipCount == 2, "skip count should accumulate while breaking")

        let thirdSkip = cycle.registerBreakSkip(requiredClicks: 3)
        assertCondition(thirdSkip == true, "third skip click should end the break")
        assertCondition(cycle.phase == .counting, "skipping the break should return to counting")
        assertCondition(cycle.retryCount == 0, "skipping before any deferral should not invent retry count")

        cycle.beginWaiting(resetRetry: true, deferredReminderPending: false)
        let snoozed = cycle.deferReminder(maxRetryCount: 3)
        assertCondition(snoozed == .deferred, "first snooze should defer instead of forcing rest")
        assertCondition(cycle.retryCount == 1, "snooze should count as one deferral")
        assertCondition(cycle.phase == .waiting, "snooze should keep the cycle waiting in the background")
        assertCondition(cycle.deferredReminderPending == true, "snooze should mark the next reminder as deferred")

        cycle.presentDeferredReminder()
        assertCondition(cycle.retryCount == 1, "showing a deferred reminder should not count a second retry")
        assertCondition(cycle.deferredReminderPending == false, "deferred marker should clear when reminder is shown")

        cycle.beginBreak(durationSeconds: 60)
        let temporaryWork = cycle.deferReminder(maxRetryCount: 3)
        assertCondition(temporaryWork == .deferred, "temporary work should use the snooze deferral path")
        assertCondition(cycle.retryCount == 2, "temporary work should keep accumulating retry count")
        assertCondition(cycle.phase == .waiting, "temporary work should leave break and wait for the next reminder")

        cycle.beginBreak(durationSeconds: 60)
        let forced = cycle.deferReminder(maxRetryCount: 3)
        assertCondition(forced == .limitReached, "third deferral should force the user to keep resting")
        assertCondition(cycle.retryCount == 3, "forced rest should keep the final retry count visible")
        assertCondition(cycle.phase == .breaking, "retry limit should keep the cycle in break phase")

        cycle.tickBreak(isUserActive: true)
        assertCondition(cycle.breakRemainingSeconds == 60, "break countdown should pause while user is active")

        cycle.tickBreak(isUserActive: false)
        assertCondition(cycle.breakRemainingSeconds == 59, "break countdown should advance only while user is idle")

        cycle.completeBreak()
        assertCondition(cycle.phase == .counting, "completed break should return to counting")
        assertCondition(cycle.retryCount == 0, "completed break should clear accumulated retries")
        assertCondition(cycle.breakSkipCount == 0, "completed break should clear skip count")
        assertCondition(cycle.breakRemainingSeconds == 0, "completed break should clear remaining break time")

        var skippedAtLimit = BreakCycle()
        skippedAtLimit.retryCount = 3
        skippedAtLimit.beginBreak(durationSeconds: 60)
        _ = skippedAtLimit.registerBreakSkip(requiredClicks: 3)
        assertCondition(skippedAtLimit.retryCount == 3, "skipping a forced break should preserve accumulated retries")
        skippedAtLimit.beginWaiting(resetRetry: false, deferredReminderPending: false)
        assertCondition(skippedAtLimit.hasReachedRetryLimit(maxRetryCount: 3), "next reminder after skipped forced break should still be at the retry limit")
        assertCondition(!skippedAtLimit.hasReachedRetryLimit(maxRetryCount: 0), "unlimited retry mode should never be treated as limit reached")

        var ignoredLimit = BreakCycle()
        ignoredLimit.beginWaiting(resetRetry: true, deferredReminderPending: false)
        _ = ignoredLimit.registerIgnoredReminder(maxRetryCount: 3)
        _ = ignoredLimit.registerIgnoredReminder(maxRetryCount: 3)
        let ignoredThird = ignoredLimit.registerIgnoredReminder(maxRetryCount: 3)
        assertCondition(ignoredThird == .deferred, "ignored reminders should not automatically enter break")
        assertCondition(ignoredLimit.phase == .waiting, "ignored reminders at the limit should continue waiting for an explicit user choice")

        var unlimited = BreakCycle()
        unlimited.beginWaiting(resetRetry: true, deferredReminderPending: false)
        for _ in 0..<6 {
            let result = unlimited.deferReminder(maxRetryCount: 0)
            assertCondition(result == .deferred, "unlimited mode should never force rest from retry count")
            unlimited.presentDeferredReminder()
        }
        assertCondition(unlimited.retryCount == 6, "unlimited mode should still preserve accumulated deferral count")

        print("BreakCycleTests passed")
    }
}
