import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct MenuStatusPresentationTests {
    static func main() {
        let working = MenuStatusPresentation(
            mode: .working,
            countdownText: "12:34",
            todayCount: 3,
            todayMinutes: 8,
            responseRate: 75
        )
        assertCondition(working.emoji == "🚶", "working mode should use a playful walking emoji")
        assertCondition(working.title == "工作中", "working mode title should be concise")
        assertCondition(working.menuBarTitle == "🚶 12:34", "menu bar should combine emoji and countdown")
        assertCondition(working.todaySummary == "今日 3 次 · 8 分钟 · 响应 75%", "today summary should include all daily signals")
        assertCondition(working.showsRestButton, "working mode should show the rest button")

        let waiting = MenuStatusPresentation(
            mode: .waiting,
            countdownText: "05:00",
            todayCount: 3,
            todayMinutes: 8,
            responseRate: 75
        )
        assertCondition(waiting.showsRestButton, "waiting mode should keep the rest button available after temporary work")

        let breaking = MenuStatusPresentation(
            mode: .breaking,
            countdownText: "45s",
            todayCount: 1,
            todayMinutes: 2,
            responseRate: nil
        )
        assertCondition(breaking.emoji == "🧘", "break mode should use a calm rest emoji")
        assertCondition(breaking.title == "休息中", "break mode title should be concise")
        assertCondition(breaking.menuBarTitle == "🧘 45s", "break menu bar title should include remaining seconds")
        assertCondition(!breaking.showsRestButton, "break mode should hide the rest button")

        let nonWorkday = MenuStatusPresentation(
            mode: .nonWorkday,
            countdownText: "--:--",
            todayCount: 0,
            todayMinutes: 0,
            responseRate: nil
        )
        assertCondition(nonWorkday.menuBarTitle == "🌙 休", "non-workday menu bar title should stay compact")
        assertCondition(nonWorkday.todaySummary == "今日 0 次 · 0 分钟", "today summary should omit missing response rate")

        for mode in allStatusModes() {
            assertCondition(
                MenuBarTextContrastPolicy.usesSystemForeground(for: mode),
                "menu bar text should use the system foreground for wallpaper-aware contrast"
            )
        }

        print("MenuStatusPresentationTests passed")
    }

    static func allStatusModes() -> [MenuStatusMode] {
        [
            .working,
            .waiting,
            .breaking,
            .paused,
            .nonWorkday,
            .beforeHours,
            .afterHours,
            .quietHours,
            .silent
        ]
    }
}
