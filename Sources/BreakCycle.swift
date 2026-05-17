import Foundation

enum BreakCyclePhase: Equatable {
    case counting
    case waiting
    case breaking
    case postLimit
}

enum BreakDeferralResult: Equatable {
    case deferred
    case limitReached
}

struct BreakCycle: Equatable {
    var phase: BreakCyclePhase = .counting
    var activeSeconds = 0
    var waitingSeconds = 0
    var retryCount = 0
    var breakRemainingSeconds = 0
    var breakSkipCount = 0
    var deferredReminderPending = false

    mutating func beginWaiting(resetRetry: Bool, deferredReminderPending: Bool) {
        phase = .waiting
        waitingSeconds = 0
        self.deferredReminderPending = deferredReminderPending
        if resetRetry {
            retryCount = 0
        }
    }

    mutating func beginBreak(durationSeconds: Int) {
        phase = .breaking
        waitingSeconds = 0
        breakRemainingSeconds = max(0, durationSeconds)
        breakSkipCount = 0
        deferredReminderPending = false
    }

    mutating func deferReminder(maxRetryCount: Int) -> BreakDeferralResult {
        retryCount += 1
        waitingSeconds = 0

        if maxRetryCount > 0 && retryCount >= maxRetryCount {
            phase = .breaking
            deferredReminderPending = false
            return .limitReached
        }

        phase = .waiting
        deferredReminderPending = true
        return .deferred
    }

    mutating func presentDeferredReminder() {
        phase = .waiting
        waitingSeconds = 0
        deferredReminderPending = false
    }

    mutating func registerIgnoredReminder(maxRetryCount: Int) -> BreakDeferralResult {
        retryCount += 1
        waitingSeconds = 0
        deferredReminderPending = false

        phase = .waiting
        return .deferred
    }

    func hasReachedRetryLimit(maxRetryCount: Int) -> Bool {
        maxRetryCount > 0 && retryCount >= maxRetryCount
    }

    @discardableResult
    mutating func registerBreakSkip(requiredClicks: Int) -> Bool {
        breakSkipCount += 1
        if breakSkipCount >= requiredClicks {
            phase = .counting
            breakRemainingSeconds = 0
            breakSkipCount = 0
            return true
        }
        return false
    }

    mutating func tickBreak(isUserActive: Bool) {
        guard phase == .breaking, !isUserActive, breakRemainingSeconds > 0 else { return }
        breakRemainingSeconds -= 1
    }

    mutating func completeBreak() {
        phase = .counting
        activeSeconds = 0
        waitingSeconds = 0
        retryCount = 0
        breakRemainingSeconds = 0
        breakSkipCount = 0
        deferredReminderPending = false
    }

    mutating func resetToCounting(clearRetry: Bool) {
        phase = .counting
        activeSeconds = 0
        waitingSeconds = 0
        breakRemainingSeconds = 0
        breakSkipCount = 0
        deferredReminderPending = false
        if clearRetry {
            retryCount = 0
        }
    }
}
