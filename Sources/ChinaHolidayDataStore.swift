import Foundation

struct ChinaHolidayYearData: Codable, Equatable {
    let year: Int
    let holidayDates: Set<String>
    let makeupWorkdayDates: Set<String>
    let updatedAt: Date
}

enum ChinaHolidayDataStoreError: Error {
    case invalidResponse
    case invalidYear
    case nonJSONResponse
    case invalidPayload
    case unpublishedYear(Int)
    case refreshFailed([Error])
}

extension ChinaHolidayDataStoreError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "节假日接口暂时不可用"
        case .invalidYear:
            return "节假日年份超出支持范围"
        case .nonJSONResponse:
            return "节假日接口返回的不是 JSON，可能被网络防护拦截"
        case .invalidPayload:
            return "节假日接口数据格式无法识别"
        case .unpublishedYear(let year):
            return "\(year) 年节假日数据暂未发布"
        case .refreshFailed(let errors):
            if errors.allSatisfy(Self.isUnpublishedYearError), let first = errors.first {
                return first.localizedDescription
            }
            if errors.contains(where: Self.isOfflineError) {
                return "当前无网络连接，继续使用内置/已缓存节假日数据"
            }
            let messages = errors.map(\.localizedDescription).filter { !$0.isEmpty }
            if messages.isEmpty {
                return "远程节假日数据更新失败"
            }
            return "远程节假日数据更新失败：\(messages.joined(separator: "；"))"
        }
    }

    private static func isOfflineError(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .timedOut:
            return true
        default:
            return false
        }
    }

    static func isUnpublishedYearError(_ error: Error) -> Bool {
        guard let storeError = error as? ChinaHolidayDataStoreError else { return false }
        switch storeError {
        case .unpublishedYear:
            return true
        case .refreshFailed(let errors):
            return !errors.isEmpty && errors.allSatisfy(Self.isUnpublishedYearError)
        default:
            return false
        }
    }
}

final class ChinaHolidayDataStore {
    private let baseURL: URL
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(baseURL: URL? = nil) {
        if let baseURL {
            self.baseURL = baseURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.baseURL = support.appendingPathComponent("DingdingWalk/Holidays", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.baseURL, withIntermediateDirectories: true)
        decoder.dateDecodingStrategy = .iso8601
        encoder.dateEncodingStrategy = .iso8601
    }

    func loadAll() -> [Int: ChinaHolidayYearData] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: baseURL, includingPropertiesForKeys: nil) else {
            return [:]
        }

        var result: [Int: ChinaHolidayYearData] = [:]
        for url in urls where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let decoded = try? decoder.decode(ChinaHolidayYearData.self, from: data) else { continue }
            result[decoded.year] = decoded
        }
        return result
    }

    func save(_ yearData: ChinaHolidayYearData) throws {
        let url = fileURL(for: yearData.year)
        let data = try encoder.encode(yearData)
        try data.write(to: url, options: .atomic)
    }

    func fetchAndStore(year: Int, session: URLSession = .shared) async throws -> ChinaHolidayYearData {
        guard (2000...2100).contains(year) else { throw ChinaHolidayDataStoreError.invalidYear }
        var errors: [Error] = []

        for url in Self.remoteURLs(for: year) {
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw ChinaHolidayDataStoreError.invalidResponse
                }
                let parsed = try Self.parseYearData(year: year, data: data)
                try save(parsed)
                return parsed
            } catch {
                errors.append(error)
            }
        }

        throw ChinaHolidayDataStoreError.refreshFailed(errors)
    }

    static func remoteURLs(for year: Int) -> [URL] {
        [
            "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json",
            "https://fastly.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json",
            "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/\(year).json"
        ].compactMap(URL.init(string:))
    }

    static func parseYearData(year: Int, data: Data) throws -> ChinaHolidayYearData {
        let firstNonWhitespace = data.first { byte in
            byte != 0x20 && byte != 0x0A && byte != 0x0D && byte != 0x09
        }
        guard firstNonWhitespace == UInt8(ascii: "{") || firstNonWhitespace == UInt8(ascii: "[") else {
            throw ChinaHolidayDataStoreError.nonJSONResponse
        }

        let payload: TimorHolidayYearResponse
        do {
            payload = try JSONDecoder().decode(TimorHolidayYearResponse.self, from: data)
        } catch {
            throw ChinaHolidayDataStoreError.invalidPayload
        }
        var holidays = Set<String>()
        var makeupWorkdays = Set<String>()

        if let days = payload.days {
            guard !days.isEmpty else {
                throw ChinaHolidayDataStoreError.unpublishedYear(year)
            }
            for item in days {
                if item.isOffDay {
                    holidays.insert(item.date)
                } else {
                    makeupWorkdays.insert(item.date)
                }
            }
        } else if let type = payload.type {
            for (monthDay, item) in type {
                let dateKey = "\(year)-\(monthDay)"
                switch item.type {
                case 2:
                    holidays.insert(dateKey)
                case 3:
                    makeupWorkdays.insert(dateKey)
                default:
                    continue
                }
            }
        } else if let holiday = payload.holiday {
            for (monthDay, item) in holiday {
                let dateKey = "\(year)-\(monthDay)"
                if item.holiday {
                    holidays.insert(dateKey)
                } else if item.isMakeupWorkday {
                    makeupWorkdays.insert(dateKey)
                }
            }
        }

        if holidays.isEmpty && makeupWorkdays.isEmpty {
            throw ChinaHolidayDataStoreError.invalidPayload
        }

        return ChinaHolidayYearData(
            year: year,
            holidayDates: holidays,
            makeupWorkdayDates: makeupWorkdays,
            updatedAt: Date()
        )
    }

    private func fileURL(for year: Int) -> URL {
        baseURL.appendingPathComponent("\(year).json")
    }
}

private struct TimorHolidayYearResponse: Decodable {
    let days: [HolidayCNDay]?
    let type: [String: TimorHolidayType]?
    let holiday: [String: TimorHolidayItem]?
}

private struct HolidayCNDay: Decodable {
    let date: String
    let isOffDay: Bool
}

private struct TimorHolidayType: Decodable {
    let type: Int
}

private struct TimorHolidayItem: Decodable {
    let holiday: Bool
    let after: Bool?

    var isMakeupWorkday: Bool {
        holiday == false && after == true
    }
}
