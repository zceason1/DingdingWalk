import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct TimerRhythmPresetTests {
    static func main() {
        let standard = TimerRhythmPreset.matching(
            workMinutes: 45,
            breakSeconds: 60,
            snoozeMinutes: 5
        )
        assertCondition(standard == .standard, "standard values should match the standard preset")

        let custom = TimerRhythmPreset.matching(
            workMinutes: 47,
            breakSeconds: 60,
            snoozeMinutes: 5
        )
        assertCondition(custom == .custom, "manual values should be treated as custom")
        assertCondition(
            TimerRhythmPreset.selectablePresets == [.light, .standard, .focus, .custom],
            "segmented control should expose custom as a first-class mode"
        )
        assertCondition(
            !TimerRhythmPreset.shouldShowCustomControls(
                isCustomExpanded: false,
                workMinutes: 45,
                breakSeconds: 60,
                snoozeMinutes: 5
            ),
            "fixed preset values should hide custom controls by default"
        )
        assertCondition(
            TimerRhythmPreset.shouldShowCustomControls(
                isCustomExpanded: true,
                workMinutes: 45,
                breakSeconds: 60,
                snoozeMinutes: 5
            ),
            "custom entry should show controls without changing preset values"
        )
        assertCondition(
            TimerRhythmPreset.shouldShowCustomControls(
                isCustomExpanded: false,
                workMinutes: 46,
                breakSeconds: 60,
                snoozeMinutes: 5
            ),
            "non-preset values should show custom controls"
        )

        let focus = TimerRhythmPreset.focus
        assertCondition(focus.workMinutes == 60, "focus preset should provide work duration")
        assertCondition(focus.breakSeconds == 120, "focus preset should provide break duration")
        assertCondition(focus.snoozeMinutes == 10, "focus preset should provide snooze duration")
        assertCondition(TimerRhythmValues.formattedBreakDuration(45) == "45 秒", "sub-minute break duration should show seconds only")
        assertCondition(TimerRhythmValues.formattedBreakDuration(60) == "1 分钟", "whole-minute break duration should show minutes only")
        assertCondition(TimerRhythmValues.formattedBreakDuration(90) == "1 分 30 秒", "mixed break duration should show minutes and seconds")
        assertCondition(TimerRhythmValues.formattedMinuteDuration(45) == "45 分钟", "minute-based durations should show the unit")
        assertCondition(TimerRhythmValues.parseBreakDuration("1 分钟") == 60, "minute display should parse back to seconds")
        assertCondition(TimerRhythmValues.parseBreakDuration("1 分 30 秒") == 90, "mixed display should parse back to seconds")
        assertCondition(TimerRhythmValues.parseBreakDuration("90") == 90, "plain numeric input should remain supported")
        assertCondition(
            TimerRhythmScale.work.minimum == 1 && TimerRhythmScale.work.maximum == 120 && TimerRhythmScale.work.step == 1,
            "work scale should reuse HealthTick's 1...120 minute range with 1 minute steps"
        )
        assertCondition(
            TimerRhythmScale.breakDuration.minimum == 20 && TimerRhythmScale.breakDuration.maximum == 900 && TimerRhythmScale.breakDuration.step == 10,
            "break scale should reuse HealthTick's 20...900 second range with 10 second steps"
        )
        assertCondition(
            TimerRhythmScale.work.tickLabels == ["1", "30", "60", "90", "120"],
            "work scale labels should show accurate reference points without changing step size"
        )
        assertCondition(
            TimerRhythmScale.breakDuration.tickLabels == ["20秒", "1分钟", "3分钟", "5分钟", "10分钟", "15分钟"],
            "break scale labels should show accurate reference points without changing step size"
        )
        assertCondition(TimerRhythmScale.work.snappedValue(for: 46) == 46, "work scale should preserve 1-minute precision")
        assertCondition(TimerRhythmScale.breakDuration.snappedValue(for: 88) == 90, "break scale should preserve 10-second precision")
        assertCondition(TimerRhythmScale.snooze.snappedValue(for: 4) == 4, "snooze scale should preserve 1-minute precision")

        print("TimerRhythmPresetTests passed")
    }
}
