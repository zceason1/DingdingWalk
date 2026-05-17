import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ReminderWindowPresentationTests {
    static func main() {
        let resting = BreakWindowPresentation(
            remainingSeconds: 125,
            warning: false,
            skipCount: 1,
            skipNeeded: 3,
            temporaryWorkMinutes: 5,
            canTemporarilyWork: true
        )
        assertCondition(resting.emoji == "🧘", "resting break should use the same calm emoji style as the menu")
        assertCondition(resting.title == "休息中", "resting break title should stay concise")
        assertCondition(resting.detail == "离开键盘，完成这次休息后会自动开始下一轮。", "resting break should explain the healthy action")
        assertCondition(resting.countdownCaption == "休息剩余", "resting break should label the countdown clearly")
        assertCondition(resting.countdownText == "02:05", "resting break should format remaining time as minutes and seconds")
        assertCondition(resting.skipButtonTitle == "跳过休息 1/3", "skip button should show the required repeated-click progress")
        assertCondition(resting.temporaryWorkButtonTitle == "临时工作，5 分钟后提醒", "temporary work title should be compact enough for the popup")
        assertCondition(resting.footnote == "检测到操作时休息倒计时会暂停；跳过需连续点击 3 次。", "footnote should retain the break rules")

        let paused = BreakWindowPresentation(
            remainingSeconds: 9,
            warning: true,
            skipCount: 2,
            skipNeeded: 3,
            temporaryWorkMinutes: 10,
            canTemporarilyWork: false
        )
        assertCondition(paused.emoji == "☕", "active input during break should use a pause-style emoji")
        assertCondition(paused.title == "休息暂停中", "warning state should make the paused break state obvious")
        assertCondition(paused.detail == "检测到操作，离开键盘后继续倒计时。", "warning state should tell the user how to resume the break")
        assertCondition(paused.countdownCaption == "暂停在", "warning state should explain why the time is not moving")
        assertCondition(paused.countdownText == "00:09", "warning countdown should still be visible")
        assertCondition(paused.temporaryWorkButtonTitle == "已达上限，请完成休息", "disabled temporary work should explain the limit")

        print("ReminderWindowPresentationTests passed")
    }
}
