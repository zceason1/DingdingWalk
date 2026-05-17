import Foundation

struct BreakWindowPresentation {
    let remainingSeconds: Int
    let warning: Bool
    let skipCount: Int
    let skipNeeded: Int
    let temporaryWorkMinutes: Int
    let canTemporarilyWork: Bool

    var emoji: String {
        return warning ? "☕" : "🧘"
    }

    var badge: String {
        return warning ? "休息暂停" : "健康休息"
    }

    var title: String {
        return warning ? "休息暂停中" : "休息中"
    }

    var detail: String {
        return warning
            ? "检测到操作，离开键盘后继续倒计时。"
            : "离开键盘，完成这次休息后会自动开始下一轮。"
    }

    var countdownCaption: String {
        return warning ? "暂停在" : "休息剩余"
    }

    var countdownText: String {
        let seconds = max(0, remainingSeconds)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    var skipButtonTitle: String {
        "跳过休息 \(skipCount)/\(skipNeeded)"
    }

    var temporaryWorkButtonTitle: String {
        canTemporarilyWork
            ? "临时工作，\(temporaryWorkMinutes) 分钟后提醒"
            : "已达上限，请完成休息"
    }

    var footnote: String {
        return "检测到操作时休息倒计时会暂停；跳过需连续点击 \(skipNeeded) 次。"
    }
}
