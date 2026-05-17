import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct StatsManagerTests {
    static func main() {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        formatter.formatOptions = [.withInternetDateTime]

        func date(_ value: String) -> Date {
            guard let parsed = formatter.date(from: value) else {
                fatalError("Invalid test date: \(value)")
            }
            return parsed
        }

        let fileURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("dingding-walk-stats-manager-tests-\(UUID().uuidString).json")
        var now = date("2026-05-14T10:00:00+08:00")
        let manager = StatsManager(fileURL: fileURL, now: { now })

        now = date("2026-05-13T10:00:00+08:00")
        manager.recordStandWithDuration(3600)

        now = date("2026-05-14T10:00:00+08:00")
        manager.recordStandWithDuration(60)
        manager.recordStandWithDuration(125)

        assertCondition(
            manager.todayStandDurationSeconds() == 185,
            "today stand duration should only include records from the current day"
        )
        assertCondition(
            manager.todayStandDurationMinutes() == 3,
            "today stand duration should display as whole minutes"
        )
        assertCondition(
            manager.totalStandDurationSeconds() == 3785,
            "historical total should remain available separately"
        )

        try? FileManager.default.removeItem(at: fileURL)
        print("StatsManagerTests passed")
    }
}
