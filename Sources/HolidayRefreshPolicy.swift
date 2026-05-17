import Foundation

struct HolidayRefreshPolicy {
    static func shouldAutoRefresh(
        currentYear: Int,
        cachedYears: Set<Int>,
        builtInYears: Set<Int>
    ) -> Bool {
        !cachedYears.contains(currentYear) && !builtInYears.contains(currentYear)
    }

    static func manualRefreshSuccessMessage(
        currentYear: Int,
        updatedYears: [Int],
        unpublishedYears: [Int]
    ) -> String {
        let nextYear = currentYear + 1
        if updatedYears.contains(currentYear), unpublishedYears.contains(nextYear) {
            return "已更新当前 \(currentYear) 节假日，次年节假日暂未公布"
        }
        let updatedText = updatedYears.map(String.init).joined(separator: " / ")
        return "已更新 \(updatedText) 节假日数据"
    }
}
