import Foundation

enum MenuStatusMode {
    case working
    case waiting
    case breaking
    case paused
    case nonWorkday
    case beforeHours
    case afterHours
    case quietHours
    case silent
}

struct MenuStatusPresentation {
    let mode: MenuStatusMode
    let countdownText: String
    let todayCount: Int
    let todayMinutes: Int
    let responseRate: Int?

    var emoji: String {
        switch mode {
        case .working: return "🚶"
        case .waiting: return "🔔"
        case .breaking: return "🧘"
        case .paused: return "⏸"
        case .nonWorkday: return "🌙"
        case .beforeHours: return "🌤"
        case .afterHours: return "🏁"
        case .quietHours: return "😴"
        case .silent: return "🤫"
        }
    }

    var title: String {
        switch mode {
        case .working: return "工作中"
        case .waiting: return "等待响应"
        case .breaking: return "休息中"
        case .paused: return "已暂停"
        case .nonWorkday: return "今日休息"
        case .beforeHours: return "未到时间"
        case .afterHours: return "已下班"
        case .quietHours: return "免提醒"
        case .silent: return "静默中"
        }
    }

    var detail: String {
        switch mode {
        case .working: return "保持节奏，适时起身"
        case .waiting: return "提醒已发出，等待操作"
        case .breaking: return "离开键盘，完成本次休息"
        case .paused: return "恢复后继续提醒"
        case .nonWorkday: return "工作安排规则今天不提醒"
        case .beforeHours: return "到上班时间后开始提醒"
        case .afterHours: return "今天的工作时段已结束"
        case .quietHours: return "当前时段不会打扰"
        case .silent: return "已超出提醒上限"
        }
    }

    var menuBarTitle: String {
        let compact: String
        switch mode {
        case .nonWorkday:
            compact = "休"
        case .quietHours:
            compact = "免"
        case .beforeHours, .afterHours, .paused:
            compact = countdownText
        default:
            compact = countdownText
        }
        return "\(emoji) \(compact)"
    }

    var todaySummary: String {
        var summary = "今日 \(todayCount) 次 · \(todayMinutes) 分钟"
        if let responseRate {
            summary += " · 响应 \(responseRate)%"
        }
        return summary
    }

    var showsRestButton: Bool {
        switch mode {
        case .working, .waiting:
            return true
        case .breaking, .paused, .nonWorkday, .beforeHours, .afterHours, .quietHours, .silent:
            return false
        }
    }
}

enum MenuBarTextContrastPolicy {
    static func usesSystemForeground(for mode: MenuStatusMode) -> Bool {
        true
    }
}
