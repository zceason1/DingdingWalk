import Foundation

enum TimerProgressPhase {
    case counting
    case waiting
    case breaking
    case postLimit
}

enum TimerProgressPolicy {
    static func shouldAdvanceTimer(in phase: TimerProgressPhase, isUserActive: Bool) -> Bool {
        switch phase {
        case .counting, .waiting, .postLimit:
            return true
        case .breaking:
            return !isUserActive
        }
    }
}
