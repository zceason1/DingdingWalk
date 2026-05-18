import Foundation

enum MenuRestActionPolicy {
    static func canStartRest(
        isPaused: Bool,
        appState: BreakCyclePhase,
        workScheduleState: WorkScheduleState
    ) -> Bool {
        guard !isPaused else { return false }
        guard case .active = workScheduleState else { return false }

        switch appState {
        case .counting, .waiting, .postLimit:
            return true
        case .breaking:
            return false
        }
    }
}
