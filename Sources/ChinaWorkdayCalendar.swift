import Foundation

enum ChinaDayType: Equatable {
    case workday
    case weekend
    case holiday
    case makeupWorkday
}

final class ChinaWorkdayCalendar {
    static let chinaTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    static let defaultHolidays: Set<String> = [
        "2026-01-01", "2026-01-02", "2026-01-03",
        "2026-02-15", "2026-02-16", "2026-02-17", "2026-02-18", "2026-02-19", "2026-02-20", "2026-02-21", "2026-02-22", "2026-02-23",
        "2026-04-04", "2026-04-05", "2026-04-06",
        "2026-05-01", "2026-05-02", "2026-05-03", "2026-05-04", "2026-05-05",
        "2026-06-19", "2026-06-20", "2026-06-21",
        "2026-09-25", "2026-09-26", "2026-09-27",
        "2026-10-01", "2026-10-02", "2026-10-03", "2026-10-04", "2026-10-05", "2026-10-06", "2026-10-07"
    ]
    static let defaultMakeupWorkdays: Set<String> = [
        "2026-01-04",
        "2026-02-14", "2026-02-28",
        "2026-05-09",
        "2026-09-20",
        "2026-10-10"
    ]
    static let defaultYears: Set<Int> = [2026]

    private var calendar: Calendar
    private var holidayDates: Set<String>
    private var makeupWorkdayDates: Set<String>

    init(
        holidayDates: Set<String> = ChinaWorkdayCalendar.defaultHolidays,
        makeupWorkdayDates: Set<String> = ChinaWorkdayCalendar.defaultMakeupWorkdays
    ) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        self.calendar = gregorian
        self.holidayDates = holidayDates
        self.makeupWorkdayDates = makeupWorkdayDates
    }

    func applyOverrides(_ overrides: [Int: ChinaHolidayYearData]) {
        var holidays = Self.defaultHolidays
        var makeups = Self.defaultMakeupWorkdays

        for item in overrides.values {
            holidays.subtract(whereYearIs: item.year)
            makeups.subtract(whereYearIs: item.year)
            holidays.formUnion(item.holidayDates)
            makeups.formUnion(item.makeupWorkdayDates)
        }

        holidayDates = holidays
        makeupWorkdayDates = makeups
    }

    func dayType(for date: Date) -> ChinaDayType {
        let key = dayKey(for: date)
        if makeupWorkdayDates.contains(key) {
            return .makeupWorkday
        }
        if holidayDates.contains(key) {
            return .holiday
        }
        let weekday = calendar.component(.weekday, from: date)
        return (weekday == 1 || weekday == 7) ? .weekend : .workday
    }

    func shouldRunReminders(on date: Date, workdayModeEnabled: Bool) -> Bool {
        guard workdayModeEnabled else { return true }
        switch dayType(for: date) {
        case .workday, .makeupWorkday:
            return true
        case .weekend, .holiday:
            return false
        }
    }

    func dayKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}

private extension Set where Element == String {
    mutating func subtract(whereYearIs year: Int) {
        let prefix = "\(year)-"
        self = filter { !$0.hasPrefix(prefix) }
    }
}
