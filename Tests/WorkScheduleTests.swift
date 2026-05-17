import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct WorkScheduleTests {
    static func main() {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        formatter.formatOptions = [.withInternetDateTime]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ChinaWorkdayCalendar.chinaTimeZone

        func date(_ value: String) -> Date {
            guard let parsed = formatter.date(from: value) else {
                fatalError("Invalid test date: \(value)")
            }
            return parsed
        }

        let defaultRange = TimeRange(
            start: TimeOfDay(hour: 9, minute: 0),
            end: TimeOfDay(hour: 18, minute: 0)
        )

        var config = WorkScheduleConfiguration.defaultValue
        config.workdayModeEnabled = true
        config.defaultRange = defaultRange

        let holidayCalendar = ChinaWorkdayCalendar()
        var evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-02T10:00:00+08:00")) == .active(source: "默认工作时段"),
            "weekday inside default hours should be active"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-02T08:30:00+08:00")) == .beforeHours(nextStart: TimeOfDay(hour: 9, minute: 0)),
            "weekday before start should surface next work start"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-02T19:00:00+08:00")) == .afterHours,
            "weekday after end should be after-hours"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-01T10:00:00+08:00")) == .nonWorkday,
            "plain Sunday should be non-workday when workday mode is on"
        )

        let biweeklySaturdayRule = RepeatingScheduleRule(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            frequencyWeeks: 2,
            anchorDateKey: "2026-03-02",
            weekday: .saturday,
            range: defaultRange
        )
        config.repeatWorkRules = [biweeklySaturdayRule]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            biweeklySaturdayRule.matches(
                date("2026-03-14T10:00:00+08:00"),
                calendar: calendar,
                dateKeyProvider: holidayCalendar.dayKey(for:)
            ),
            "biweekly rule should match the anchored alternate Saturday"
        )
        assertCondition(
            !biweeklySaturdayRule.matches(
                date("2026-03-21T10:00:00+08:00"),
                calendar: calendar,
                dateKeyProvider: holidayCalendar.dayKey(for:)
            ),
            "biweekly rule should skip the off-cycle Saturday"
        )

        assertCondition(
            evaluator.state(at: date("2026-03-21T10:00:00+08:00")) == .nonWorkday,
            "non-matching Saturday should still be non-workday"
        )

        config.repeatWorkRules = [biweeklySaturdayRule]
        config.workdayModeEnabled = false
        config.manualWorkdays = [.monday, .tuesday, .wednesday, .thursday, .friday]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-14T10:00:00+08:00")) == .nonWorkday,
            "user-visible repeating work rules should no longer activate extra workdays"
        )

        config = WorkScheduleConfiguration.defaultValue
        config.workHoursEnabled = false
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-02T08:30:00+08:00")) == .active(source: "工作日"),
            "disabled work hours should make selected workdays active before the configured start"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-02T19:00:00+08:00")) == .active(source: "工作日"),
            "disabled work hours should make selected workdays active after the configured end"
        )

        config = WorkScheduleConfiguration.defaultValue
        config.workdayModeEnabled = true
        config.defaultRange = defaultRange

        config.repeatQuietRules = [
            RepeatingScheduleRule(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                frequencyWeeks: 1,
                anchorDateKey: "2026-03-02",
                weekday: .thursday,
                range: TimeRange(
                    start: TimeOfDay(hour: 14, minute: 0),
                    end: TimeOfDay(hour: 16, minute: 0)
                )
            )
        ]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-05T14:30:00+08:00")) == .quietHours(source: "重复免提醒时段"),
            "meeting quiet rule should win over the default work range"
        )

        config.repeatQuietRules = [
            RepeatingScheduleRule(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!,
                frequencyWeeks: 1,
                anchorDateKey: "2026-03-02",
                weekday: nil,
                range: TimeRange(
                    start: TimeOfDay(hour: 12, minute: 0),
                    end: TimeOfDay(hour: 13, minute: 0)
                )
            )
        ]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-03T12:30:00+08:00")) == .quietHours(source: "重复免提醒时段"),
            "quiet rule without weekday should apply every day"
        )

        config.repeatQuietRules = [
            RepeatingScheduleRule(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000006")!,
                frequencyWeeks: 1,
                anchorDateKey: "2026-03-02",
                weekday: nil,
                weekdays: [.tuesday, .thursday],
                range: TimeRange(
                    start: TimeOfDay(hour: 15, minute: 0),
                    end: TimeOfDay(hour: 16, minute: 0)
                )
            )
        ]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-03T15:30:00+08:00")) == .quietHours(source: "重复免提醒时段"),
            "quiet rule should match one of multiple selected weekdays"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-04T15:30:00+08:00")) == .active(source: "默认工作时段"),
            "quiet rule should skip weekdays not in the selected weekday set"
        )

        config.dateOverrides = [
            SpecialDateOverride(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
                dateKey: "2026-03-10",
                name: "客户会议",
                disablesAllReminders: false,
                customWorkRange: TimeRange(
                    start: TimeOfDay(hour: 10, minute: 0),
                    end: TimeOfDay(hour: 16, minute: 0)
                ),
                customQuietRange: TimeRange(
                    start: TimeOfDay(hour: 12, minute: 0),
                    end: TimeOfDay(hour: 13, minute: 0)
                )
            )
        ]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-10T09:30:00+08:00")) == .beforeHours(nextStart: TimeOfDay(hour: 10, minute: 0)),
            "override work range should replace the default start time"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-10T12:30:00+08:00")) == .quietHours(source: "客户会议"),
            "named override quiet range should surface the custom name"
        )

        assertCondition(
            evaluator.transition(from: .quietHours(source: "重复免提醒时段"), to: .active(source: "默认工作时段")) == .resetAndResume,
            "leaving a quiet period should restart the work round"
        )
        assertCondition(
            evaluator.transition(from: .active(source: "默认工作时段"), to: .quietHours(source: "重复免提醒时段")) == .freezeTimers,
            "entering a quiet period should freeze timers"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-01T10:00:00+08:00"), bypassWorkday: true) == .active(source: "手动启用"),
            "manual today-bypass should activate a non-workday without changing quiet or time-range logic"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-01T08:30:00+08:00"), bypassWorkday: true) == .beforeHours(nextStart: TimeOfDay(hour: 9, minute: 0)),
            "manual today-bypass should still respect the default work start time"
        )

        config = WorkScheduleConfiguration.defaultValue
        config.workdayModeEnabled = false
        config.manualWorkdays = [.monday, .tuesday, .wednesday, .thursday, .friday]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-07T10:00:00+08:00")) == .nonWorkday,
            "manual weekday selection should block unselected Saturdays when legal workday mode is off"
        )

        config.manualWorkdays.insert(.saturday)
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-07T10:00:00+08:00")) == .active(source: "默认工作时段"),
            "manual weekday selection should allow selected Saturdays when legal workday mode is off"
        )

        config.workdayModeEnabled = true
        config.manualWorkdays = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-07T10:00:00+08:00")) == .nonWorkday,
            "legal workday mode should take priority over manual selected Saturdays"
        )

        let bigWeekAnchor = WorkScheduleConfiguration.anchorDateForBiweeklySaturday(
            currentWeekContains: date("2026-03-02T10:00:00+08:00"),
            currentWeekIsBig: true,
            calendar: calendar
        )
        assertCondition(
            bigWeekAnchor == "2026-02-23",
            "big-week shortcut should store an internal anchor that makes the current Saturday a workday"
        )

        config = WorkScheduleConfiguration.defaultValue
        config.applyWorkPattern(.bigSmallWeek(currentWeekIsBig: true), referenceDate: date("2026-03-02T10:00:00+08:00"), calendar: calendar)
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-07T10:00:00+08:00")) == .active(source: "大小周"),
            "big week should enable the current week's Saturday"
        )
        assertCondition(
            evaluator.state(at: date("2026-03-14T10:00:00+08:00")) == .nonWorkday,
            "big-small week should skip the following Saturday"
        )

        config.workdayModeEnabled = true
        evaluator = WorkScheduleEvaluator(configuration: config, holidayCalendar: holidayCalendar)

        assertCondition(
            evaluator.state(at: date("2026-03-07T10:00:00+08:00")) == .nonWorkday,
            "legal workday mode should disable internal big-small week Saturday logic"
        )

        config.applyWorkPattern(.doubleWeekend, referenceDate: date("2026-03-02T10:00:00+08:00"), calendar: calendar)
        assertCondition(
            config.repeatWorkRules.isEmpty && config.manualWorkdays == [.monday, .tuesday, .wednesday, .thursday, .friday],
            "switching to double weekend should clear shortcut-generated biweekly Saturday rules"
        )

        print("WorkScheduleTests passed")
    }
}
