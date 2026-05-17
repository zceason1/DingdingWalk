import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct TimerRhythmDraftTests {
    static func main() {
        let current = TimerRhythmValues(workMinutes: 45, breakSeconds: 60, snoozeMinutes: 5)
        var draft = TimerRhythmDraft(
            selectedMode: .standard,
            savedCustomValues: TimerRhythmValues(workMinutes: 40, breakSeconds: 90, snoozeMinutes: 6),
            currentValues: current
        )

        draft.select(.custom)
        assertCondition(draft.selectedMode == .custom, "custom should be a first-class selectable mode")
        assertCondition(draft.visibleValues == current, "custom mode should inherit the previous preset values")
        assertCondition(draft.commitCurrentValues() == TimerRhythmCommit(
            mode: .custom,
            values: current,
            saveAsCustom: true
        ), "entering custom from a preset should not change duration values")

        draft.adjustWork(by: 5)
        assertCondition(draft.visibleValues.workMinutes == 50, "custom work adjustment should update the current custom values")
        assertCondition(draft.commitCurrentValues() == TimerRhythmCommit(
            mode: .custom,
            values: TimerRhythmValues(workMinutes: 50, breakSeconds: 60, snoozeMinutes: 5),
            saveAsCustom: true
        ), "custom edits should be immediately committable")

        draft.setCustomValues(TimerRhythmValues(workMinutes: 7, breakSeconds: 25, snoozeMinutes: 4))
        assertCondition(
            draft.visibleValues == TimerRhythmValues(workMinutes: 7, breakSeconds: 30, snoozeMinutes: 4),
            "custom values should keep HealthTick step precision instead of snapping to visible labels"
        )

        draft.select(.focus)
        assertCondition(draft.visibleValues == TimerRhythmValues(workMinutes: 60, breakSeconds: 120, snoozeMinutes: 10), "fixed presets should use fixed values")
        assertCondition(draft.commitCurrentValues() == TimerRhythmCommit(
            mode: .focus,
            values: TimerRhythmValues(workMinutes: 60, breakSeconds: 120, snoozeMinutes: 10),
            saveAsCustom: false
        ), "fixed preset commit should not overwrite saved custom values")

        print("TimerRhythmDraftTests passed")
    }
}
