import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct SettingsManagerWorkScheduleTests {
    static func main() {
        let suiteName = "SettingsManagerWorkScheduleTests"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            fatalError("Could not create suite")
        }
        defaults.removePersistentDomain(forName: suiteName)

        let manager = SettingsManager(defaults: defaults)
        assertCondition(manager.workScheduleConfiguration == .defaultValue, "default schedule config should match the spec")
        assertCondition(manager.workdayModeEnabled == false, "bridge workday mode should default to false")
        assertCondition(manager.breakDurationSeconds == 60, "break duration should default independently from snooze duration")
        assertCondition(manager.snoozeDuration == 5, "snooze duration should keep its own default")
        assertCondition(manager.screenLockBehavior == .smart, "screen lock behavior should default to smart handling")
        assertCondition(manager.countScreenLockAsBreak == true, "screen lock should count as break by default once resting")

        manager.breakDurationSeconds = 180
        manager.snoozeDuration = 7
        manager.screenLockBehavior = .countBreakOnly
        let durationReloaded = SettingsManager(defaults: defaults)
        assertCondition(durationReloaded.breakDurationSeconds == 180, "break duration should persist separately")
        assertCondition(durationReloaded.snoozeDuration == 7, "snooze duration should not be overwritten by break duration")
        assertCondition(durationReloaded.screenLockBehavior == .countBreakOnly, "screen lock behavior should persist")
        assertCondition(durationReloaded.resetOnScreenLock == false, "legacy reset flag should mirror behavior persistence")
        assertCondition(durationReloaded.countScreenLockAsBreak == true, "legacy break flag should mirror behavior persistence")

        let legacySuiteName = "SettingsManagerWorkScheduleTests.legacy"
        guard let legacyDefaults = UserDefaults(suiteName: legacySuiteName) else {
            fatalError("Could not create legacy suite")
        }
        legacyDefaults.removePersistentDomain(forName: legacySuiteName)
        legacyDefaults.set(true, forKey: "resetOnScreenLock")
        legacyDefaults.set(false, forKey: "countScreenLockAsBreak")
        let legacyLockReloaded = SettingsManager(defaults: legacyDefaults)
        assertCondition(
            legacyLockReloaded.screenLockBehavior == .resetWorkOnly,
            "legacy two-flag screen-lock settings should map to the matching behavior"
        )

        defaults.set(true, forKey: "workdayModeEnabled")
        let legacyReloaded = SettingsManager(defaults: defaults)
        assertCondition(
            legacyReloaded.workScheduleConfiguration.workdayModeEnabled == true,
            "legacy workday key should seed the config bridge before JSON exists"
        )
        defaults.removeObject(forKey: "workdayModeEnabled")

        var updated = WorkScheduleConfiguration.defaultValue
        updated.workdayModeEnabled = true
        updated.defaultRange = TimeRange(
            start: TimeOfDay(hour: 10, minute: 0),
            end: TimeOfDay(hour: 19, minute: 0)
        )
        updated.manualWorkdays = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        updated.workPattern = .singleWeekend
        updated.biweeklySaturdayAnchorDateKey = "2026-02-23"
        updated.workHoursEnabled = false
        updated.repeatQuietRules = [
            RepeatingScheduleRule(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!,
                frequencyWeeks: 1,
                anchorDateKey: "2026-03-02",
                weekday: nil,
                weekdays: [.tuesday, .thursday],
                range: TimeRange(
                    start: TimeOfDay(hour: 12, minute: 0),
                    end: TimeOfDay(hour: 13, minute: 0)
                )
            )
        ]
        updated.dateOverrides = [
            SpecialDateOverride(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!,
                dateKey: "2026-03-11",
                name: "全天培训",
                disablesAllReminders: true,
                customWorkRange: nil,
                customQuietRange: nil
            )
        ]

        manager.workScheduleConfiguration = updated

        let reloaded = SettingsManager(defaults: defaults)
        assertCondition(reloaded.workScheduleConfiguration == updated, "encoded work schedule should round-trip")
        assertCondition(reloaded.workdayModeEnabled == true, "bridge property should reflect the stored config")

        reloaded.workdayModeEnabled = false
        assertCondition(
            SettingsManager(defaults: defaults).workScheduleConfiguration.workdayModeEnabled == false,
            "bridge setter should update the stored schedule config"
        )

        print("SettingsManagerWorkScheduleTests passed")
    }
}
