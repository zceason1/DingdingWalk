import Foundation

extension Notification.Name {
    static let dingdingWalkStatsDidReset = Notification.Name("DingdingWalkStatsDidReset")
}

struct DailyRecord: Codable {
    var date: String
    var standCount: Int          // 确认站立次数（所有来源）
    var reminderCount: Int       // 发出提醒次数（进入 WAITING 次数）
    var walkIntentCount: Int     // 用户点「走走」次数
    var standDurationSeconds: Int = 0  // 累计站立秒数
}

class StatsManager {
    static let shared = StatsManager()
    private var records: [String: DailyRecord] = [:]
    private let customFileURL: URL?
    private let nowProvider: () -> Date

    private var fileURL: URL {
        if let customFileURL {
            return customFileURL
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("DingdingWalk", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("stats.json")
    }

    init(fileURL: URL? = nil, now: @escaping () -> Date = Date.init) {
        self.customFileURL = fileURL
        self.nowProvider = now
        load()
    }

    // MARK: - Record Events

    func recordStandWithDuration(_ seconds: Int) {
        mutate {
            $0.standCount += 1
            $0.standDurationSeconds += max(0, seconds)
        }
    }

    func recordReminder() {
        mutate { $0.reminderCount += 1 }
    }

    func recordWalkIntent() {
        mutate { $0.walkIntentCount += 1 }
    }

    func resetAll() {
        records.removeAll()
        save()
        NotificationCenter.default.post(name: .dingdingWalkStatsDidReset, object: self)
    }

    // MARK: - Queries

    func todayCount() -> Int                { today()?.standCount ?? 0 }
    func todayReminders() -> Int            { today()?.reminderCount ?? 0 }
    func todayIntents() -> Int              { today()?.walkIntentCount ?? 0 }
    func todayStandDurationSeconds() -> Int { today()?.standDurationSeconds ?? 0 }
    func todayStandDurationMinutes() -> Int { todayStandDurationSeconds() / 60 }

    // 响应率：成功起身次数 / 发出提醒次数
    func todayCompletionRate() -> Double {
        let reminders = todayReminders()
        guard reminders > 0 else { return 0 }
        return min(Double(todayCount()) / Double(reminders), 1.0)
    }

    func recentDays(_ n: Int = 7) -> [(date: String, count: Int)] {
        let cal = Calendar.current
        return (0..<n).reversed().map { ago in
            let date = cal.date(byAdding: .day, value: -ago, to: nowProvider())!
            let key = dateKey(date)
            return (key, records[key]?.standCount ?? 0)
        }
    }

    func currentStreak() -> Int {
        let cal = Calendar.current
        var streak = 0
        var date = todayCount() == 0
            ? cal.date(byAdding: .day, value: -1, to: nowProvider())!
            : nowProvider()
        while true {
            guard let r = records[dateKey(date)], r.standCount > 0 else { break }
            streak += 1
            date = cal.date(byAdding: .day, value: -1, to: date)!
        }
        return streak
    }

    func totalStands() -> Int {
        records.values.reduce(0) { $0 + $1.standCount }
    }

    func totalStandDurationSeconds() -> Int {
        records.values.reduce(0) { $0 + $1.standDurationSeconds }
    }

    // MARK: - Helpers

    private func today() -> DailyRecord? { records[dateKey(nowProvider())] }

    private func mutate(_ block: (inout DailyRecord) -> Void) {
        let key = dateKey(nowProvider())
        var record = records[key] ?? DailyRecord(date: key, standCount: 0, reminderCount: 0, walkIntentCount: 0, standDurationSeconds: 0)
        block(&record)
        records[key] = record
        save()
    }

    private func dateKey(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: DailyRecord].self, from: data)
        else { return }
        records = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
