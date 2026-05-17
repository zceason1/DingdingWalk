import Foundation

func assertStoreCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ChinaHolidayDataStoreTests {
    static func main() throws {
        let json = """
        {
          "code": 0,
          "holiday": {
            "01-01": { "holiday": true, "name": "元旦", "wage": 3 },
            "01-04": { "holiday": false, "name": "元旦后调休", "wage": 1, "after": true, "target": "元旦" }
          },
          "type": {
            "01-01": { "type": 2, "name": "元旦", "week": 4 },
            "01-02": { "type": 2, "name": "元旦", "week": 5 },
            "01-03": { "type": 2, "name": "元旦", "week": 6 },
            "01-04": { "type": 3, "name": "元旦后调休", "week": 7 },
            "01-05": { "type": 0, "name": "周一", "week": 1 }
          }
        }
        """.data(using: .utf8)!

        let parsed = try ChinaHolidayDataStore.parseYearData(year: 2026, data: json)
        assertStoreCondition(parsed.year == 2026, "year should be preserved")
        assertStoreCondition(parsed.holidayDates.contains("2026-01-01"), "holiday dates should include 2026-01-01")
        assertStoreCondition(parsed.holidayDates.contains("2026-01-03"), "holiday dates should include 2026-01-03")
        assertStoreCondition(parsed.makeupWorkdayDates == ["2026-01-04"], "makeup workday should include only 2026-01-04")
        assertStoreCondition(!parsed.holidayDates.contains("2026-01-05"), "normal workdays should not be promoted to holidays")
        assertStoreCondition(
            ChinaHolidayDataStore.remoteURLs(for: 2026).map(\.absoluteString) == [
                "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/2026.json",
                "https://fastly.jsdelivr.net/gh/NateScarlet/holiday-cn@master/2026.json",
                "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/2026.json"
            ],
            "remote holiday year endpoints should only use open static data sources"
        )

        let holidayCNJSON = """
        {
          "$schema": "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/schema.json",
          "year": 2026,
          "days": [
            { "name": "元旦", "date": "2026-01-01", "isOffDay": true },
            { "name": "元旦", "date": "2026-01-04", "isOffDay": false }
          ]
        }
        """.data(using: .utf8)!

        let holidayCNParsed = try ChinaHolidayDataStore.parseYearData(year: 2026, data: holidayCNJSON)
        assertStoreCondition(holidayCNParsed.holidayDates == ["2026-01-01"], "holiday-cn isOffDay=true should become a holiday")
        assertStoreCondition(holidayCNParsed.makeupWorkdayDates == ["2026-01-04"], "holiday-cn isOffDay=false should become a makeup workday")

        let holidayOnlyJSON = """
        {
          "code": 0,
          "holiday": {
            "04-04": { "holiday": true, "name": "清明节", "wage": 3 },
            "04-05": { "holiday": true, "name": "清明节", "wage": 3 },
            "04-06": { "holiday": true, "name": "清明节", "wage": 3 },
            "04-07": { "holiday": false, "name": "周二", "wage": 1 }
          }
        }
        """.data(using: .utf8)!

        let holidayOnlyParsed = try ChinaHolidayDataStore.parseYearData(year: 2026, data: holidayOnlyJSON)
        assertStoreCondition(holidayOnlyParsed.holidayDates == ["2026-04-04", "2026-04-05", "2026-04-06"], "holiday-only payload should parse official holidays")
        assertStoreCondition(holidayOnlyParsed.makeupWorkdayDates.isEmpty, "normal non-holiday days should not become makeup workdays")

        let cloudflareHTML = """
        <!DOCTYPE html><html><head><title>Just a moment...</title></head><body></body></html>
        """.data(using: .utf8)!
        do {
            _ = try ChinaHolidayDataStore.parseYearData(year: 2026, data: cloudflareHTML)
            assertStoreCondition(false, "HTML challenge response should fail with a readable error")
        } catch {
            assertStoreCondition(
                error.localizedDescription.contains("节假日接口返回的不是 JSON"),
                "HTML challenge response should explain the remote API problem"
            )
        }

        let invalidJSON = """
        { "code": 0, "message": "ok" }
        """.data(using: .utf8)!
        do {
            _ = try ChinaHolidayDataStore.parseYearData(year: 2026, data: invalidJSON)
            assertStoreCondition(false, "missing holiday fields should fail with a readable error")
        } catch {
            assertStoreCondition(
                error.localizedDescription.contains("节假日接口数据格式无法识别"),
                "invalid JSON payload should not surface Foundation's generic data read error"
            )
        }

        let unpublishedJSON = """
        {
          "year": 2027,
          "papers": [],
          "days": []
        }
        """.data(using: .utf8)!
        do {
            _ = try ChinaHolidayDataStore.parseYearData(year: 2027, data: unpublishedJSON)
            assertStoreCondition(false, "empty holiday-cn days should be treated as unpublished data")
        } catch {
            assertStoreCondition(
                error.localizedDescription.contains("2027 年节假日数据暂未发布"),
                "unpublished next-year data should not look like a broken refresh"
            )
        }

        let store = ChinaHolidayDataStore(baseURL: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dingding-walk-tests", isDirectory: true))
        try store.save(parsed)
        let loaded = store.loadAll()
        assertStoreCondition(loaded[2026]?.holidayDates == parsed.holidayDates, "saved data should round-trip")

        let offlineError = URLError(.notConnectedToInternet)
        assertStoreCondition(
            ChinaHolidayDataStoreError.refreshFailed([offlineError]).localizedDescription.contains("当前无网络连接"),
            "not-connected network failures should explain that refresh needs network access"
        )
        assertStoreCondition(
            ChinaHolidayDataStoreError.isUnpublishedYearError(
                ChinaHolidayDataStoreError.refreshFailed([
                    ChinaHolidayDataStoreError.unpublishedYear(2027)
                ])
            ),
            "refresh failures caused only by unpublished year data should be classified as unpublished"
        )

        print("ChinaHolidayDataStoreTests passed")
    }
}
