import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct HolidayRefreshPolicyTests {
    static func main() {
        assertCondition(
            !HolidayRefreshPolicy.shouldAutoRefresh(
                currentYear: 2026,
                cachedYears: [2026],
                builtInYears: []
            ),
            "current year cache should avoid automatic refresh"
        )
        assertCondition(
            !HolidayRefreshPolicy.shouldAutoRefresh(
                currentYear: 2026,
                cachedYears: [],
                builtInYears: [2026]
            ),
            "current year built-in data should avoid automatic refresh"
        )
        assertCondition(
            HolidayRefreshPolicy.shouldAutoRefresh(
                currentYear: 2027,
                cachedYears: [2026],
                builtInYears: [2026]
            ),
            "new year without cache or built-in data should automatically refresh"
        )
        assertCondition(
            HolidayRefreshPolicy.manualRefreshSuccessMessage(
                currentYear: 2031,
                updatedYears: [2031],
                unpublishedYears: [2032]
            ) == "已更新当前 2031 节假日，次年节假日暂未公布",
            "manual refresh should describe current-year success and unpublished next-year data"
        )
        assertCondition(
            HolidayRefreshPolicy.manualRefreshSuccessMessage(
                currentYear: 2031,
                updatedYears: [2031],
                unpublishedYears: []
            ) == "已更新 2031 节假日数据",
            "manual refresh should keep the normal success message when all requested years update"
        )

        print("HolidayRefreshPolicyTests passed")
    }
}
