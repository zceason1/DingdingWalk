import Cocoa
import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct SettingsWindowHolidayRefreshTests {
    static func main() {
        _ = NSApplication.shared

        let originalConfiguration = SettingsManager.shared.workScheduleConfiguration
        defer {
            SettingsManager.shared.workScheduleConfiguration = originalConfiguration
        }

        var configuration = WorkScheduleConfiguration.defaultValue
        configuration.workdayModeEnabled = true
        configuration.defaultRange = TimeRange(
            start: TimeOfDay(hour: 9, minute: 0),
            end: TimeOfDay(hour: 18, minute: 0)
        )
        SettingsManager.shared.workScheduleConfiguration = configuration

        let controller = SettingsWindowController()
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        formatter.formatOptions = [.withInternetDateTime]

        guard let testDate = formatter.date(from: "2026-03-02T10:00:00+08:00") else {
            fatalError("Invalid test date")
        }

        assertCondition(
            controller.currentWorkScheduleState(at: testDate) == .active(source: "默认工作时段"),
            "known weekday should be active before applying refreshed holiday overrides"
        )

        let overrides = [
            2026: ChinaHolidayYearData(
                year: 2026,
                holidayDates: ["2026-03-02"],
                makeupWorkdayDates: [],
                updatedAt: Date(timeIntervalSince1970: 0)
            )
        ]
        controller.applyHolidayOverrides(overrides)

        assertCondition(
            controller.currentWorkScheduleState(at: testDate) == .nonWorkday,
            "settings window should use refreshed holiday overrides for schedule status"
        )

        print("SettingsWindowHolidayRefreshTests passed")
    }
}
