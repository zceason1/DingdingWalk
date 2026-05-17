import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ChinaWorkdayCalendarTests {
    static func main() {
        let workdayCalendar = ChinaWorkdayCalendar()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]

        func date(_ value: String) -> Date {
            guard let date = formatter.date(from: value) else {
                fatalError("Invalid test date: \(value)")
            }
            return date
        }

        assertCondition(workdayCalendar.dayType(for: date("2026-02-18")) == .holiday, "2026-02-18 should be a Spring Festival holiday")
        assertCondition(workdayCalendar.dayType(for: date("2026-02-28")) == .makeupWorkday, "2026-02-28 should be a makeup workday")
        assertCondition(workdayCalendar.dayType(for: date("2026-03-02")) == .workday, "2026-03-02 should be a normal workday")
        assertCondition(workdayCalendar.dayType(for: date("2026-03-01")) == .weekend, "2026-03-01 should be a normal weekend")
        assertCondition(workdayCalendar.shouldRunReminders(on: date("2026-10-02"), workdayModeEnabled: false), "disabled mode should always run reminders")
        assertCondition(!workdayCalendar.shouldRunReminders(on: date("2026-10-02"), workdayModeEnabled: true), "National Day holiday should not run reminders")
        assertCondition(workdayCalendar.shouldRunReminders(on: date("2026-10-10"), workdayModeEnabled: true), "2026-10-10 should run due to makeup workday")

        print("ChinaWorkdayCalendarTests passed")
    }
}
