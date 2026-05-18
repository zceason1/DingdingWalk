import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct OnboardingSettingsDraftTests {
    static func main() {
        let suiteName = "OnboardingSettingsDraftTests"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            fatalError("Could not create suite")
        }
        defaults.removePersistentDomain(forName: suiteName)

        let manager = SettingsManager(defaults: defaults)
        let anchorDate = WorkScheduleEvaluator.anchorDateFormatter.date(from: "2026-05-18")!

        OnboardingSettingsDraft(
            workStart: TimeOfDay(hour: 10, minute: 0),
            workEnd: TimeOfDay(hour: 19, minute: 30),
            lunchStart: TimeOfDay(hour: 12, minute: 15),
            lunchEnd: TimeOfDay(hour: 13, minute: 15),
            workdays: [.monday, .wednesday, .friday],
            workDurationMinutes: 47,
            breakDurationSeconds: 125,
            snoozeDurationMinutes: 8,
            screenLockBehavior: .countBreakOnly
        ).apply(to: manager, anchorDate: anchorDate)

        let reloaded = SettingsManager(defaults: defaults)
        let configuration = reloaded.workScheduleConfiguration

        assertCondition(reloaded.workDurationMinutes == 47, "onboarding should persist work duration")
        assertCondition(reloaded.breakDurationSeconds == 130, "onboarding should snap break duration to scale")
        assertCondition(reloaded.snoozeDuration == 8, "onboarding should persist snooze duration")
        assertCondition(reloaded.timerRhythmMode == .custom, "onboarding rhythm should be stored as custom")
        assertCondition(reloaded.screenLockBehavior == .countBreakOnly, "onboarding should persist lock-screen behavior")
        assertCondition(configuration.workHoursEnabled, "onboarding should enable work hours")
        assertCondition(configuration.defaultRange == TimeRange(start: TimeOfDay(hour: 10, minute: 0), end: TimeOfDay(hour: 19, minute: 30)), "onboarding should persist work range")
        assertCondition(configuration.manualWorkdays == [.monday, .wednesday, .friday], "onboarding should persist selected weekdays")
        assertCondition(configuration.workPattern == .custom, "custom weekday selection should be reflected in work pattern")
        assertCondition(configuration.repeatQuietRules.count == 1, "onboarding should create one quiet rule")
        assertCondition(configuration.repeatQuietRules[0].range == TimeRange(start: TimeOfDay(hour: 12, minute: 15), end: TimeOfDay(hour: 13, minute: 15)), "onboarding should persist lunch quiet range")
        assertCondition(configuration.repeatQuietRules[0].weekdays == Set(WorkWeekday.allCases), "lunch quiet rule should apply every selected workday evaluation can filter by active workdays")

        print("OnboardingSettingsDraftTests passed")
    }
}
