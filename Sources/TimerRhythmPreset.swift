import Foundation

enum TimerRhythmPreset: Int, CaseIterable {
    case light
    case standard
    case focus
    case custom

    var title: String {
        switch self {
        case .light: return "轻量"
        case .standard: return "标准"
        case .focus: return "专注"
        case .custom: return "自定义"
        }
    }

    var detail: String {
        switch self {
        case .light: return "短周期，适合碎片任务"
        case .standard: return "平衡提醒频率和打断感"
        case .focus: return "长周期，适合深度工作"
        case .custom: return "按下方数值微调"
        }
    }

    var workMinutes: Int {
        switch self {
        case .light: return 25
        case .standard: return 45
        case .focus: return 60
        case .custom: return 45
        }
    }

    var breakSeconds: Int {
        switch self {
        case .light: return 45
        case .standard: return 60
        case .focus: return 120
        case .custom: return 60
        }
    }

    var snoozeMinutes: Int {
        switch self {
        case .light: return 3
        case .standard: return 5
        case .focus: return 10
        case .custom: return 5
        }
    }

    static var selectablePresets: [TimerRhythmPreset] {
        [.light, .standard, .focus, .custom]
    }

    static func matching(workMinutes: Int, breakSeconds: Int, snoozeMinutes: Int) -> TimerRhythmPreset {
        for preset in [TimerRhythmPreset.light, .standard, .focus] {
            if preset.workMinutes == workMinutes,
               preset.breakSeconds == breakSeconds,
               preset.snoozeMinutes == snoozeMinutes {
                return preset
            }
        }
        return .custom
    }

    static func shouldShowCustomControls(
        isCustomExpanded: Bool,
        workMinutes: Int,
        breakSeconds: Int,
        snoozeMinutes: Int
    ) -> Bool {
        isCustomExpanded || matching(
            workMinutes: workMinutes,
            breakSeconds: breakSeconds,
            snoozeMinutes: snoozeMinutes
        ) == .custom
    }
}

struct TimerRhythmValues: Equatable, Codable {
    var workMinutes: Int
    var breakSeconds: Int
    var snoozeMinutes: Int

    static let standard = TimerRhythmValues(workMinutes: 45, breakSeconds: 60, snoozeMinutes: 5)

    static func formattedMinuteDuration(_ minutes: Int) -> String {
        "\(max(0, minutes)) 分钟"
    }

    static func formattedBreakDuration(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let minutes = clamped / 60
        let remainingSeconds = clamped % 60
        if minutes > 0, remainingSeconds > 0 {
            return "\(minutes) 分 \(remainingSeconds) 秒"
        }
        if minutes > 0 {
            return "\(minutes) 分钟"
        }
        return "\(remainingSeconds) 秒"
    }

    static func parseBreakDuration(_ text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let direct = Int(trimmed) {
            return direct
        }

        let numbers = trimmed.split { !$0.isNumber }.compactMap { Int($0) }
        guard !numbers.isEmpty else { return 0 }
        if trimmed.contains("分") {
            let minutes = numbers[0]
            let seconds = numbers.count > 1 ? numbers[1] : 0
            return minutes * 60 + seconds
        }
        return numbers[0]
    }
}

struct TimerRhythmScale {
    let minimum: Int
    let maximum: Int
    let step: Int
    let referenceTicks: [Int]
    let labelFormatter: (Int) -> String

    var tickCount: Int { referenceTicks.count }

    var tickLabels: [String] {
        referenceTicks.map(labelFormatter)
    }

    var boundaryTickLabels: [String] {
        [labelFormatter(minimum), labelFormatter(maximum)]
    }

    func snappedValue(for rawValue: Int) -> Int {
        let clamped = min(max(rawValue, minimum), maximum)
        let offset = clamped - minimum
        let snappedOffset = Int((Double(offset) / Double(step)).rounded()) * step
        return min(max(minimum + snappedOffset, minimum), maximum)
    }

    static let work = TimerRhythmScale(
        minimum: 1,
        maximum: 120,
        step: 1,
        referenceTicks: [1, 30, 60, 90, 120],
        labelFormatter: { "\($0)" }
    )

    static let breakDuration = TimerRhythmScale(
        minimum: 20,
        maximum: 900,
        step: 10,
        referenceTicks: [20, 60, 180, 300, 600, 900],
        labelFormatter: TimerRhythmScale.formattedCompactSeconds
    )

    static let snooze = TimerRhythmScale(
        minimum: 1,
        maximum: 30,
        step: 1,
        referenceTicks: [1, 5, 10, 15, 30],
        labelFormatter: { "\($0)" }
    )

    private static func formattedCompactSeconds(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        if minutes > 0, remainingSeconds > 0 {
            return "\(minutes)分\(remainingSeconds)秒"
        }
        if minutes > 0 {
            return "\(minutes)分钟"
        }
        return "\(seconds)秒"
    }
}

struct TimerRhythmCommit: Equatable {
    let mode: TimerRhythmPreset
    let values: TimerRhythmValues
    let saveAsCustom: Bool
}

struct TimerRhythmDraft {
    private(set) var selectedMode: TimerRhythmPreset
    private var savedCustomValues: TimerRhythmValues
    private var fixedDraftValues: TimerRhythmValues

    init(
        selectedMode: TimerRhythmPreset,
        savedCustomValues: TimerRhythmValues,
        currentValues: TimerRhythmValues
    ) {
        self.selectedMode = selectedMode
        self.savedCustomValues = savedCustomValues
        self.fixedDraftValues = selectedMode == .custom ? savedCustomValues : currentValues
    }

    var visibleValues: TimerRhythmValues {
        selectedMode == .custom ? savedCustomValues : values(for: selectedMode)
    }

    mutating func select(_ mode: TimerRhythmPreset) {
        let previousValues = visibleValues
        selectedMode = mode
        if mode == .custom {
            savedCustomValues = previousValues
            fixedDraftValues = previousValues
        } else {
            fixedDraftValues = values(for: mode)
        }
    }

    mutating func adjustWork(by delta: Int) {
        guard selectedMode == .custom else { return }
        savedCustomValues.workMinutes = TimerRhythmScale.work.snappedValue(for: savedCustomValues.workMinutes + delta)
    }

    mutating func adjustBreak(by delta: Int) {
        guard selectedMode == .custom else { return }
        savedCustomValues.breakSeconds = TimerRhythmScale.breakDuration.snappedValue(for: savedCustomValues.breakSeconds + delta)
    }

    mutating func adjustSnooze(by delta: Int) {
        guard selectedMode == .custom else { return }
        savedCustomValues.snoozeMinutes = TimerRhythmScale.snooze.snappedValue(for: savedCustomValues.snoozeMinutes + delta)
    }

    mutating func setCustomValues(_ values: TimerRhythmValues) {
        guard selectedMode == .custom else { return }
        savedCustomValues = TimerRhythmValues(
            workMinutes: TimerRhythmScale.work.snappedValue(for: values.workMinutes),
            breakSeconds: TimerRhythmScale.breakDuration.snappedValue(for: values.breakSeconds),
            snoozeMinutes: TimerRhythmScale.snooze.snappedValue(for: values.snoozeMinutes)
        )
    }

    func commitCurrentValues() -> TimerRhythmCommit {
        TimerRhythmCommit(
            mode: selectedMode,
            values: visibleValues,
            saveAsCustom: selectedMode == .custom
        )
    }

    private func values(for preset: TimerRhythmPreset) -> TimerRhythmValues {
        switch preset {
        case .light, .standard, .focus:
            return TimerRhythmValues(
                workMinutes: preset.workMinutes,
                breakSeconds: preset.breakSeconds,
                snoozeMinutes: preset.snoozeMinutes
            )
        case .custom:
            return savedCustomValues
        }
    }
}
