import Foundation

enum OnboardingWeekdaySelection {
    static func toggled(_ weekday: WorkWeekday, in selectedWorkdays: Set<WorkWeekday>) -> Set<WorkWeekday> {
        if selectedWorkdays.contains(weekday) {
            guard selectedWorkdays.count > 1 else { return selectedWorkdays }
            return selectedWorkdays.subtracting([weekday])
        }
        return selectedWorkdays.union([weekday])
    }
}
