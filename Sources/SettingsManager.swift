import Foundation

final class SettingsManager {
    static let shared = SettingsManager()

    private enum Keys {
        static let workDurationMinutes = "workDurationMinutes"
        static let intervalMinutes = "intervalMinutes"
        static let breakDurationSeconds = "breakDurationSeconds"
        static let snoozeDuration = "snoozeDuration"
        static let timerRhythmMode = "timerRhythmMode"
        static let customTimerRhythmValues = "customTimerRhythmValues"
        static let maxRetryCount = "maxRetryCount"
        static let workdayModeEnabled = "workdayModeEnabled"
        static let workScheduleConfiguration = "workScheduleConfiguration"
        static let reminderStyle = "reminderStyle"
        static let screenSelectionMode = "screenSelectionMode"
        static let fixedScreenIdentifier = "fixedScreenIdentifier"
        static let temporaryRunDayKey = "temporaryRunDayKey"
        static let reminderBody = "reminderBody"
        static let selectedSound = "selectedSound"
        static let screenLockBehavior = "screenLockBehavior"
        static let resetOnScreenLock = "resetOnScreenLock"
        static let countScreenLockAsBreak = "countScreenLockAsBreak"
        static let hasLaunchedBefore = "hasLaunchedBefore"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // 工作时长（分钟）
    var workDurationMinutes: Int {
        get {
            if defaults.object(forKey: Keys.workDurationMinutes) != nil {
                return max(defaults.integer(forKey: Keys.workDurationMinutes), 1).nonZero ?? 45
            }
            if defaults.object(forKey: Keys.intervalMinutes) != nil {
                return max(defaults.integer(forKey: Keys.intervalMinutes), 1).nonZero ?? 45
            }
            return 45
        }
        set { defaults.set(newValue, forKey: Keys.workDurationMinutes) }
    }

    // 兼容旧逻辑，内部逐步迁移到 workDurationMinutes
    var intervalMinutes: Int {
        get { workDurationMinutes }
        set { workDurationMinutes = newValue }
    }

    // 稍后提醒间隔（分钟）— 同时作为无操作重推间隔
    var snoozeDuration: Int {
        get {
            guard defaults.object(forKey: Keys.snoozeDuration) != nil else { return 5 }
            return max(defaults.integer(forKey: Keys.snoozeDuration), 1)
        }
        set { defaults.set(newValue, forKey: Keys.snoozeDuration) }
    }

    // 正式休息时长（秒），与稍后提醒/临时工作间隔分开
    var breakDurationSeconds: Int {
        get {
            guard defaults.object(forKey: Keys.breakDurationSeconds) != nil else { return 60 }
            return max(defaults.integer(forKey: Keys.breakDurationSeconds), 20)
        }
        set { defaults.set(max(newValue, 20), forKey: Keys.breakDurationSeconds) }
    }

    var timerRhythmMode: TimerRhythmPreset {
        get {
            if let raw = defaults.object(forKey: Keys.timerRhythmMode) as? Int,
               let mode = TimerRhythmPreset(rawValue: raw) {
                return mode
            }
            return TimerRhythmPreset.matching(
                workMinutes: workDurationMinutes,
                breakSeconds: breakDurationSeconds,
                snoozeMinutes: snoozeDuration
            )
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.timerRhythmMode) }
    }

    var customTimerRhythmValues: TimerRhythmValues {
        get {
            guard let data = defaults.data(forKey: Keys.customTimerRhythmValues),
                  let decoded = try? decoder.decode(TimerRhythmValues.self, from: data) else {
                return TimerRhythmValues(
                    workMinutes: workDurationMinutes,
                    breakSeconds: breakDurationSeconds,
                    snoozeMinutes: snoozeDuration
                )
            }
            return decoded
        }
        set {
            let clamped = TimerRhythmValues(
                workMinutes: min(max(newValue.workMinutes, 1), 120),
                breakSeconds: min(max(newValue.breakSeconds, 20), 900),
                snoozeMinutes: min(max(newValue.snoozeMinutes, 1), 120)
            )
            let data = try? encoder.encode(clamped)
            defaults.set(data, forKey: Keys.customTimerRhythmValues)
        }
    }

    // 最大重试次数（0 = 一直重试）
    var maxRetryCount: Int {
        get {
            guard defaults.object(forKey: Keys.maxRetryCount) != nil else { return 3 }
            return defaults.integer(forKey: Keys.maxRetryCount)
        }
        set { defaults.set(newValue, forKey: Keys.maxRetryCount) }
    }

    // 走动确认阈值（秒），兼容旧调用，实际使用正式休息时长
    var walkConfirmSeconds: Int { breakDurationSeconds }

    // 走走超时（秒）
    let walkTimeoutSeconds: Int = 600

    var workScheduleConfiguration: WorkScheduleConfiguration {
        get {
            guard let data = defaults.data(forKey: Keys.workScheduleConfiguration),
                  let decoded = try? decoder.decode(WorkScheduleConfiguration.self, from: data) else {
                var fallback = WorkScheduleConfiguration.defaultValue
                if defaults.object(forKey: Keys.workdayModeEnabled) != nil {
                    fallback.workdayModeEnabled = defaults.bool(forKey: Keys.workdayModeEnabled)
                }
                return fallback
            }
            return decoded
        }
        set {
            let data = try? encoder.encode(newValue)
            defaults.set(data, forKey: Keys.workScheduleConfiguration)
        }
    }

    // 仅在中国法定工作日提醒
    var workdayModeEnabled: Bool {
        get { workScheduleConfiguration.workdayModeEnabled }
        set {
            var configuration = workScheduleConfiguration
            configuration.workdayModeEnabled = newValue
            workScheduleConfiguration = configuration
        }
    }

    // 提醒位置
    var reminderStyle: ReminderStyle {
        get {
            let raw = defaults.string(forKey: Keys.reminderStyle) ?? ReminderStyle.center.rawValue
            return ReminderStyle(rawValue: raw) ?? .center
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.reminderStyle) }
    }

    // 多屏策略
    var screenSelectionMode: ScreenSelectionMode {
        get {
            let raw = defaults.string(forKey: Keys.screenSelectionMode) ?? ScreenSelectionMode.followMouse.rawValue
            return ScreenSelectionMode(rawValue: raw) ?? .followMouse
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.screenSelectionMode) }
    }

    var fixedScreenIdentifier: String? {
        get { defaults.string(forKey: Keys.fixedScreenIdentifier) }
        set { defaults.set(newValue, forKey: Keys.fixedScreenIdentifier) }
    }

    var temporaryRunDayKey: String? {
        get { defaults.string(forKey: Keys.temporaryRunDayKey) }
        set { defaults.set(newValue, forKey: Keys.temporaryRunDayKey) }
    }

    // 提醒文案（body，支持 %d 替换分钟数）
    var reminderBody: String {
        get { defaults.string(forKey: Keys.reminderBody) ?? "已经连续工作 %d 分钟了，起来活动一下吧～" }
        set { defaults.set(newValue, forKey: Keys.reminderBody) }
    }

    // 声音
    var selectedSound: String {
        get { defaults.string(forKey: Keys.selectedSound) ?? "Glass" }
        set { defaults.set(newValue, forKey: Keys.selectedSound) }
    }

    var screenLockBehavior: ScreenLockBehavior {
        get {
            if defaults.object(forKey: Keys.screenLockBehavior) != nil,
               let behavior = ScreenLockBehavior(rawValue: defaults.integer(forKey: Keys.screenLockBehavior)) {
                return behavior
            }
            return ScreenLockBehavior.from(
                resetOnScreenLock: legacyResetOnScreenLock,
                countScreenLockAsBreak: legacyCountScreenLockAsBreak
            )
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.screenLockBehavior)
            defaults.set(newValue.resetsWorkTimer, forKey: Keys.resetOnScreenLock)
            defaults.set(newValue.countsLockedBreak, forKey: Keys.countScreenLockAsBreak)
        }
    }

    // 兼容旧版本的两个锁屏开关；新版本以 screenLockBehavior 为准。
    var resetOnScreenLock: Bool {
        get { screenLockBehavior.resetsWorkTimer }
        set {
            screenLockBehavior = ScreenLockBehavior.from(
                resetOnScreenLock: newValue,
                countScreenLockAsBreak: countScreenLockAsBreak
            )
        }
    }

    var countScreenLockAsBreak: Bool {
        get { screenLockBehavior.countsLockedBreak }
        set {
            screenLockBehavior = ScreenLockBehavior.from(
                resetOnScreenLock: resetOnScreenLock,
                countScreenLockAsBreak: newValue
            )
        }
    }

    // 首次启动
    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Keys.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Keys.hasLaunchedBefore) }
    }
}

private extension SettingsManager {
    var legacyResetOnScreenLock: Bool {
        guard defaults.object(forKey: Keys.resetOnScreenLock) != nil else { return true }
        return defaults.bool(forKey: Keys.resetOnScreenLock)
    }

    var legacyCountScreenLockAsBreak: Bool {
        guard defaults.object(forKey: Keys.countScreenLockAsBreak) != nil else { return true }
        return defaults.bool(forKey: Keys.countScreenLockAsBreak)
    }
}

private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
