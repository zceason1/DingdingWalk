import Foundation

struct TimeOfDay: Codable, Equatable, Comparable {
    let hour: Int
    let minute: Int

    static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }

    var minutesSinceMidnight: Int { (hour * 60) + minute }

    init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    init(date: Date, calendar: Calendar) {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: comps.hour ?? 0, minute: comps.minute ?? 0)
    }
}

struct TimeRange: Codable, Equatable {
    let start: TimeOfDay
    let end: TimeOfDay

    func contains(_ date: Date, calendar: Calendar) -> Bool {
        let current = TimeOfDay(date: date, calendar: calendar).minutesSinceMidnight
        return start.minutesSinceMidnight <= current && current < end.minutesSinceMidnight
    }
}

enum WorkWeekday: Int, CaseIterable, Codable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
}

enum WorkPattern: Codable, Equatable {
    case doubleWeekend
    case singleWeekend
    case bigSmallWeek(currentWeekIsBig: Bool)
    case custom
}

struct RepeatingScheduleRule: Codable, Equatable, Identifiable {
    let id: UUID
    let frequencyWeeks: Int
    let anchorDateKey: String
    let weekday: WorkWeekday?
    let weekdays: Set<WorkWeekday>?
    let range: TimeRange

    init(
        id: UUID,
        frequencyWeeks: Int,
        anchorDateKey: String,
        weekday: WorkWeekday?,
        weekdays: Set<WorkWeekday>? = nil,
        range: TimeRange
    ) {
        self.id = id
        self.frequencyWeeks = frequencyWeeks
        self.anchorDateKey = anchorDateKey
        self.weekday = weekday
        self.weekdays = weekdays
        self.range = range
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.frequencyWeeks = try container.decode(Int.self, forKey: .frequencyWeeks)
        self.anchorDateKey = try container.decode(String.self, forKey: .anchorDateKey)
        self.weekday = try container.decodeIfPresent(WorkWeekday.self, forKey: .weekday)
        self.weekdays = try container.decodeIfPresent(Set<WorkWeekday>.self, forKey: .weekdays)
        self.range = try container.decode(TimeRange.self, forKey: .range)
    }

    func matches(_ date: Date, calendar: Calendar, dateKeyProvider: (Date) -> String) -> Bool {
        guard let anchorDate = WorkScheduleEvaluator.anchorDateFormatter.date(from: anchorDateKey) else { return false }
        let frequency = max(frequencyWeeks, 1)
        let anchorDay = calendar.startOfDay(for: anchorDate)
        let currentDay = calendar.startOfDay(for: date)

        guard currentDay >= anchorDay else { return false }

        if let weekdays, !weekdays.isEmpty {
            guard let currentWeekday = WorkWeekday(rawValue: calendar.component(.weekday, from: date)),
                  weekdays.contains(currentWeekday) else {
                return false
            }
            let dayDifference = calendar.dateComponents([.day], from: anchorDay, to: currentDay).day ?? -1
            guard dayDifference >= 0 else { return false }
            return (dayDifference / 7) % frequency == 0
        }

        guard let weekday else {
            let dayDifference = calendar.dateComponents([.day], from: anchorDay, to: currentDay).day ?? -1
            guard dayDifference >= 0 else { return false }
            return (dayDifference / 7) % frequency == 0
        }

        guard calendar.component(.weekday, from: date) == weekday.rawValue else { return false }
        let anchorWeekday = calendar.component(.weekday, from: anchorDay)
        let daysUntilFirstOccurrence = (weekday.rawValue - anchorWeekday + 7) % 7
        guard let firstOccurrence = calendar.date(byAdding: .day, value: daysUntilFirstOccurrence, to: anchorDay) else {
            return false
        }
        guard currentDay >= firstOccurrence else { return false }

        let dayDifference = calendar.dateComponents([.day], from: firstOccurrence, to: currentDay).day ?? -1
        guard dayDifference >= 0, dayDifference % 7 == 0 else { return false }

        // Count matching weekdays from the first occurrence after the anchor using 1-based indexing.
        let occurrenceIndex = (dayDifference / 7) + 1
        return occurrenceIndex % frequency == 0
    }
}

struct SpecialDateOverride: Codable, Equatable, Identifiable {
    let id: UUID
    let dateKey: String
    let name: String?
    let disablesAllReminders: Bool
    let customWorkRange: TimeRange?
    let customQuietRange: TimeRange?

    init(
        id: UUID,
        dateKey: String,
        name: String? = nil,
        disablesAllReminders: Bool,
        customWorkRange: TimeRange?,
        customQuietRange: TimeRange?
    ) {
        self.id = id
        self.dateKey = dateKey
        self.name = name
        self.disablesAllReminders = disablesAllReminders
        self.customWorkRange = customWorkRange
        self.customQuietRange = customQuietRange
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.dateKey = try container.decode(String.self, forKey: .dateKey)
        self.name = try container.decodeIfPresent(String.self, forKey: .name)
        self.disablesAllReminders = try container.decode(Bool.self, forKey: .disablesAllReminders)
        self.customWorkRange = try container.decodeIfPresent(TimeRange.self, forKey: .customWorkRange)
        self.customQuietRange = try container.decodeIfPresent(TimeRange.self, forKey: .customQuietRange)
    }

    var displayName: String? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct WorkScheduleConfiguration: Codable, Equatable {
    var workdayModeEnabled: Bool
    var manualWorkdays: Set<WorkWeekday>
    var workPattern: WorkPattern
    var biweeklySaturdayAnchorDateKey: String?
    var workHoursEnabled: Bool
    var defaultRange: TimeRange
    var repeatWorkRules: [RepeatingScheduleRule]
    var repeatQuietRules: [RepeatingScheduleRule]
    var dateOverrides: [SpecialDateOverride]

    static let biweeklySaturdayShortcutRuleID = UUID(uuidString: "7B973713-4B07-4E67-9B8B-2D4D9D6AF951")!
    static let doubleWeekendWorkdays: Set<WorkWeekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    static let singleWeekendWorkdays: Set<WorkWeekday> = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday]

    static let defaultValue = WorkScheduleConfiguration(
        workdayModeEnabled: false,
        manualWorkdays: doubleWeekendWorkdays,
        workPattern: .doubleWeekend,
        biweeklySaturdayAnchorDateKey: nil,
        workHoursEnabled: true,
        defaultRange: TimeRange(
            start: TimeOfDay(hour: 9, minute: 0),
            end: TimeOfDay(hour: 18, minute: 0)
        ),
        repeatWorkRules: [],
        repeatQuietRules: [],
        dateOverrides: []
    )

    init(
        workdayModeEnabled: Bool,
        manualWorkdays: Set<WorkWeekday>,
        workPattern: WorkPattern,
        biweeklySaturdayAnchorDateKey: String?,
        workHoursEnabled: Bool,
        defaultRange: TimeRange,
        repeatWorkRules: [RepeatingScheduleRule],
        repeatQuietRules: [RepeatingScheduleRule],
        dateOverrides: [SpecialDateOverride]
    ) {
        self.workdayModeEnabled = workdayModeEnabled
        self.manualWorkdays = manualWorkdays
        self.workPattern = workPattern
        self.biweeklySaturdayAnchorDateKey = biweeklySaturdayAnchorDateKey
        self.workHoursEnabled = workHoursEnabled
        self.defaultRange = defaultRange
        self.repeatWorkRules = repeatWorkRules
        self.repeatQuietRules = repeatQuietRules
        self.dateOverrides = dateOverrides
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.workdayModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .workdayModeEnabled) ?? false
        self.manualWorkdays = try container.decodeIfPresent(Set<WorkWeekday>.self, forKey: .manualWorkdays) ?? Self.doubleWeekendWorkdays
        self.workPattern = try container.decodeIfPresent(WorkPattern.self, forKey: .workPattern) ?? Self.inferredPattern(for: manualWorkdays)
        self.biweeklySaturdayAnchorDateKey = try container.decodeIfPresent(String.self, forKey: .biweeklySaturdayAnchorDateKey)
        self.workHoursEnabled = try container.decodeIfPresent(Bool.self, forKey: .workHoursEnabled) ?? true
        self.defaultRange = try container.decodeIfPresent(TimeRange.self, forKey: .defaultRange) ?? Self.defaultValue.defaultRange
        self.repeatWorkRules = try container.decodeIfPresent([RepeatingScheduleRule].self, forKey: .repeatWorkRules) ?? []
        self.repeatQuietRules = try container.decodeIfPresent([RepeatingScheduleRule].self, forKey: .repeatQuietRules) ?? []
        self.dateOverrides = try container.decodeIfPresent([SpecialDateOverride].self, forKey: .dateOverrides) ?? []
    }

    mutating func applyManualWorkdays(_ workdays: Set<WorkWeekday>) {
        manualWorkdays = workdays
        workPattern = Self.inferredPattern(for: workdays)
        biweeklySaturdayAnchorDateKey = nil
        removeBiweeklySaturdayShortcutRule()
    }

    mutating func applyWorkPattern(
        _ pattern: WorkPattern,
        referenceDate: Date = Date(),
        calendar: Calendar
    ) {
        removeBiweeklySaturdayShortcutRule()
        workPattern = pattern

        switch pattern {
        case .doubleWeekend:
            manualWorkdays = Self.doubleWeekendWorkdays
            biweeklySaturdayAnchorDateKey = nil
        case .singleWeekend:
            manualWorkdays = Self.singleWeekendWorkdays
            biweeklySaturdayAnchorDateKey = nil
        case .custom:
            biweeklySaturdayAnchorDateKey = nil
        case .bigSmallWeek(let currentWeekIsBig):
            manualWorkdays = Self.doubleWeekendWorkdays
            let anchor = Self.anchorDateForBiweeklySaturday(
                currentWeekContains: referenceDate,
                currentWeekIsBig: currentWeekIsBig,
                calendar: calendar
            )
            biweeklySaturdayAnchorDateKey = anchor
            repeatWorkRules.append(
                RepeatingScheduleRule(
                    id: Self.biweeklySaturdayShortcutRuleID,
                    frequencyWeeks: 2,
                    anchorDateKey: anchor,
                    weekday: .saturday,
                    range: defaultRange
                )
            )
        }
    }

    mutating func syncBiweeklySaturdayShortcutRange() {
        guard let index = repeatWorkRules.firstIndex(where: { $0.id == Self.biweeklySaturdayShortcutRuleID }) else {
            return
        }
        repeatWorkRules[index] = RepeatingScheduleRule(
            id: Self.biweeklySaturdayShortcutRuleID,
            frequencyWeeks: 2,
            anchorDateKey: repeatWorkRules[index].anchorDateKey,
            weekday: .saturday,
            range: defaultRange
        )
    }

    static func inferredPattern(for workdays: Set<WorkWeekday>) -> WorkPattern {
        if workdays == doubleWeekendWorkdays {
            return .doubleWeekend
        }
        if workdays == singleWeekendWorkdays {
            return .singleWeekend
        }
        return .custom
    }

    static func anchorDateForBiweeklySaturday(
        currentWeekContains date: Date,
        currentWeekIsBig: Bool,
        calendar: Calendar
    ) -> String {
        let weekday = calendar.component(.weekday, from: date)
        let daysSinceMonday = (weekday - WorkWeekday.monday.rawValue + 7) % 7
        let startOfDay = calendar.startOfDay(for: date)
        let currentMonday = calendar.date(byAdding: .day, value: -daysSinceMonday, to: startOfDay) ?? startOfDay
        let anchor = currentWeekIsBig
            ? (calendar.date(byAdding: .day, value: -7, to: currentMonday) ?? currentMonday)
            : currentMonday
        return WorkScheduleEvaluator.anchorDateFormatter.string(from: anchor)
    }

    private mutating func removeBiweeklySaturdayShortcutRule() {
        repeatWorkRules.removeAll { $0.id == Self.biweeklySaturdayShortcutRuleID }
    }
}

enum WorkScheduleState: Equatable {
    case nonWorkday
    case beforeHours(nextStart: TimeOfDay)
    case active(source: String)
    case quietHours(source: String)
    case afterHours
}

enum WorkScheduleTransitionAction: Equatable {
    case continueTimers
    case freezeTimers
    case resetAndResume
    case resetAndFreeze
}

private struct LabeledTimeRange {
    let range: TimeRange
    let source: String
}

struct WorkScheduleEvaluator {
    static let anchorDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    let configuration: WorkScheduleConfiguration
    let holidayCalendar: ChinaWorkdayCalendar
    private let calendar: Calendar

    init(configuration: WorkScheduleConfiguration, holidayCalendar: ChinaWorkdayCalendar) {
        self.configuration = configuration
        self.holidayCalendar = holidayCalendar
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        self.calendar = gregorian
    }

    func state(at date: Date, bypassWorkday: Bool = false) -> WorkScheduleState {
        let dateKey = holidayCalendar.dayKey(for: date)
        if let override = configuration.dateOverrides.first(where: { $0.dateKey == dateKey }) {
            if override.disablesAllReminders { return .nonWorkday }
            let overrideSource = override.displayName ?? "特殊日期覆盖"
            let workRanges = override.customWorkRange.map { [LabeledTimeRange(range: $0, source: overrideSource)] } ?? baseWorkRanges(for: date, bypassWorkday: bypassWorkday)
            let quietRanges = override.customQuietRange.map { [$0] } ?? matchingRanges(from: configuration.repeatQuietRules, at: date)
            let quietSource = override.customQuietRange == nil ? "重复免提醒时段" : overrideSource
            return classify(date: date, workRanges: workRanges, quietRanges: quietRanges, quietSource: quietSource)
        }

        let workRanges = baseWorkRanges(for: date, bypassWorkday: bypassWorkday)
        let quietRanges = matchingRanges(from: configuration.repeatQuietRules, at: date)
        return classify(date: date, workRanges: workRanges, quietRanges: quietRanges, quietSource: "重复免提醒时段")
    }

    func transition(from previous: WorkScheduleState?, to current: WorkScheduleState) -> WorkScheduleTransitionAction {
        switch (previous, current) {
        case (_, .active) where previous == nil:
            return .resetAndResume
        case (.some(.active), .active):
            return .continueTimers
        case (.some(.quietHours), .active), (.some(.beforeHours), .active), (.some(.afterHours), .active), (.some(.nonWorkday), .active):
            return .resetAndResume
        case (.some(.active), .quietHours), (.some(.active), .beforeHours), (.some(.active), .afterHours):
            return .freezeTimers
        case (_, .nonWorkday):
            return .resetAndFreeze
        default:
            return .freezeTimers
        }
    }

    private func baseWorkRanges(for date: Date, bypassWorkday: Bool) -> [LabeledTimeRange] {
        let internalWorkRanges = internalBigSmallWeekRanges(for: date)
        let followsWorkdayCalendar = holidayCalendar.shouldRunReminders(on: date, workdayModeEnabled: configuration.workdayModeEnabled)
        let followsManualWorkdays = configuration.manualWorkdays.contains(WorkWeekday(rawValue: calendar.component(.weekday, from: date)) ?? .monday)

        if configuration.workdayModeEnabled {
            guard bypassWorkday || followsWorkdayCalendar else {
                return []
            }

            let defaultSource = bypassWorkday && !followsWorkdayCalendar ? "手动启用" : workdaySource
            return [LabeledTimeRange(range: workdayRange, source: defaultSource)]
        }

        guard bypassWorkday || followsManualWorkdays else {
            return internalWorkRanges
        }

        let defaultSource = bypassWorkday && !followsManualWorkdays ? "手动启用" : workdaySource
        return [LabeledTimeRange(range: workdayRange, source: defaultSource)] + internalWorkRanges
    }

    private var workdayRange: TimeRange {
        configuration.workHoursEnabled
            ? configuration.defaultRange
            : TimeRange(start: TimeOfDay(hour: 0, minute: 0), end: TimeOfDay(hour: 23, minute: 59))
    }

    private var workdaySource: String {
        configuration.workHoursEnabled ? "默认工作时段" : "工作日"
    }

    private func internalBigSmallWeekRanges(for date: Date) -> [LabeledTimeRange] {
        guard !configuration.workdayModeEnabled else { return [] }
        guard let rule = configuration.repeatWorkRules.first(where: { $0.id == WorkScheduleConfiguration.biweeklySaturdayShortcutRuleID }),
              rule.matches(date, calendar: calendar, dateKeyProvider: holidayCalendar.dayKey(for:)) else {
            return []
        }
        return [
            LabeledTimeRange(
                range: configuration.workHoursEnabled ? rule.range : workdayRange,
                source: "大小周"
            )
        ]
    }

    private func matchingRanges(from rules: [RepeatingScheduleRule], at date: Date) -> [TimeRange] {
        rules
            .filter { $0.matches(date, calendar: calendar, dateKeyProvider: holidayCalendar.dayKey(for:)) }
            .map(\.range)
    }

    private func classify(
        date: Date,
        workRanges: [LabeledTimeRange],
        quietRanges: [TimeRange],
        quietSource: String
    ) -> WorkScheduleState {
        guard !workRanges.isEmpty else { return .nonWorkday }

        guard let activeRange = workRanges.first(where: { $0.range.contains(date, calendar: calendar) }) else {
            let currentMinutes = TimeOfDay(date: date, calendar: calendar).minutesSinceMidnight
            let starts = workRanges.map(\.range.start.minutesSinceMidnight).sorted()
            if let nextStart = starts.first(where: { currentMinutes < $0 }) {
                return .beforeHours(nextStart: TimeOfDay(hour: nextStart / 60, minute: nextStart % 60))
            }
            return .afterHours
        }

        if quietRanges.contains(where: { $0.contains(date, calendar: calendar) }) {
            return .quietHours(source: quietSource)
        }
        return .active(source: activeRange.source)
    }
}
