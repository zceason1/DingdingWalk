import Foundation

enum ScreenLockBehavior: Int, CaseIterable, Codable, Equatable {
    case smart = 0
    case resetWorkOnly = 1
    case countBreakOnly = 2
    case off = 3

    var title: String {
        switch self {
        case .smart: return "智能处理"
        case .resetWorkOnly: return "只重置工作"
        case .countBreakOnly: return "只计入休息"
        case .off: return "不处理"
        }
    }

    var detail: String {
        switch self {
        case .smart:
            return "工作中锁屏会重新开始本轮工作；休息中锁屏会计入休息时间。"
        case .resetWorkOnly:
            return "只在未进入休息时重置工作计时，休息中锁屏不抵扣倒计时。"
        case .countBreakOnly:
            return "只在已开始休息时抵扣休息倒计时，工作中锁屏不重置计时。"
        case .off:
            return "锁屏不影响工作计时或休息倒计时。"
        }
    }

    var resetsWorkTimer: Bool {
        self == .smart || self == .resetWorkOnly
    }

    var countsLockedBreak: Bool {
        self == .smart || self == .countBreakOnly
    }

    static func from(resetOnScreenLock: Bool, countScreenLockAsBreak: Bool) -> ScreenLockBehavior {
        switch (resetOnScreenLock, countScreenLockAsBreak) {
        case (true, true):
            return .smart
        case (true, false):
            return .resetWorkOnly
        case (false, true):
            return .countBreakOnly
        case (false, false):
            return .off
        }
    }
}
