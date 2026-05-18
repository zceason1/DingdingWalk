import Foundation

struct OnboardingSettingsDraft {
    var workStart: TimeOfDay
    var workEnd: TimeOfDay
    var lunchStart: TimeOfDay
    var lunchEnd: TimeOfDay
    var workdays: Set<WorkWeekday>
    var workDurationMinutes: Int
    var breakDurationSeconds: Int
    var snoozeDurationMinutes: Int
    var screenLockBehavior: ScreenLockBehavior

    static let defaultValue = OnboardingSettingsDraft(
        workStart: TimeOfDay(hour: 9, minute: 0),
        workEnd: TimeOfDay(hour: 18, minute: 0),
        lunchStart: TimeOfDay(hour: 12, minute: 0),
        lunchEnd: TimeOfDay(hour: 13, minute: 0),
        workdays: WorkScheduleConfiguration.doubleWeekendWorkdays,
        workDurationMinutes: 45,
        breakDurationSeconds: 60,
        snoozeDurationMinutes: 5,
        screenLockBehavior: .smart
    )

    func apply(to settings: SettingsManager, anchorDate: Date = Date()) {
        settings.workDurationMinutes = TimerRhythmScale.work.snappedValue(for: workDurationMinutes)
        settings.breakDurationSeconds = TimerRhythmScale.breakDuration.snappedValue(for: breakDurationSeconds)
        settings.snoozeDuration = TimerRhythmScale.snooze.snappedValue(for: snoozeDurationMinutes)
        settings.screenLockBehavior = screenLockBehavior
        settings.timerRhythmMode = .custom
        settings.customTimerRhythmValues = TimerRhythmValues(
            workMinutes: settings.workDurationMinutes,
            breakSeconds: settings.breakDurationSeconds,
            snoozeMinutes: settings.snoozeDuration
        )

        var configuration = settings.workScheduleConfiguration
        configuration.workHoursEnabled = true
        configuration.defaultRange = TimeRange(start: workStart, end: workEnd)
        configuration.applyManualWorkdays(workdays)
        configuration.repeatQuietRules = [
            RepeatingScheduleRule(
                id: UUID(),
                frequencyWeeks: 1,
                anchorDateKey: WorkScheduleEvaluator.anchorDateFormatter.string(from: anchorDate),
                weekday: nil,
                weekdays: Set(WorkWeekday.allCases),
                range: TimeRange(start: lunchStart, end: lunchEnd)
            )
        ]
        settings.workScheduleConfiguration = configuration
    }
}
