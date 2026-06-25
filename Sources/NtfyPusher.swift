import Foundation

enum NtfyError: Error {
    case invalidURL
    case invalidResponse
    case server(status: Int)
}

/// 负责把提醒推送到 ntfy 服务器。
/// 纯逻辑 + 网络层，便于单测。推送失败不应影响提醒主流程，调用方可忽略错误。
struct NtfyPusher {
    /// 频道名允许的字符集（小写字母 + 数字）。
    private static let topicAlphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
    static let topicPrefix = "dingding-walk-"
    static let defaultServer = "https://ntfy.sh"

    /// 生成一个难以猜测的专属频道名：前缀 + 10 位随机字符。
    static func generateTopic(length: Int = 10) -> String {
        var suffix = ""
        for _ in 0..<max(1, length) {
            let index = Int(arc4random_uniform(UInt32(topicAlphabet.count)))
            suffix.append(topicAlphabet[index])
        }
        return topicPrefix + suffix
    }

    /// 清洗用户输入的频道名：只保留 ntfy 允许的字符（字母、数字、`-`、`_`），去掉空白。
    static func sanitizeTopic(_ raw: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        return String(raw.trimmingCharacters(in: .whitespacesAndNewlines).filter { allowed.contains($0) })
    }

    /// 归一化服务器地址，去掉尾部斜杠。
    static func normalizedServer(_ server: String) -> String {
        var trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed.isEmpty ? defaultServer : trimmed
    }

    /// 二维码 / 复制使用的频道完整地址：`{server}/{topic}`。
    static func qrPayload(server: String, topic: String) -> String {
        "\(normalizedServer(server))/\(topic)"
    }

    /// 把任意字符串编码为 HTTP header 安全的形式。
    /// 纯 ASCII 原样返回；含非 ASCII（如中文）时用 RFC 2047 Base64 编码，避免乱码。
    static func encodeHeaderValue(_ value: String) -> String {
        if value.allSatisfy({ $0.isASCII }) {
            return value
        }
        let base64 = Data(value.utf8).base64EncodedString()
        return "=?UTF-8?B?\(base64)?="
    }

    /// 构造推送请求。topic / server 非法时返回 nil。
    static func makeRequest(
        server: String,
        topic: String,
        title: String,
        body: String,
        priority: Int
    ) -> URLRequest? {
        let trimmedTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTopic.isEmpty,
              let url = URL(string: "\(normalizedServer(server))/\(trimmedTopic)") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(encodeHeaderValue(title), forHTTPHeaderField: "Title")
        request.setValue(String(min(max(priority, 1), 5)), forHTTPHeaderField: "Priority")
        request.setValue("walking", forHTTPHeaderField: "Tags")
        request.httpBody = body.data(using: .utf8)
        return request
    }

    /// 发送一条推送。抛出错误供测试 / 测试按钮使用；提醒主流程调用时可忽略。
    @discardableResult
    func push(
        server: String,
        topic: String,
        title: String,
        body: String,
        priority: Int,
        session: URLSession = .shared
    ) async throws -> Bool {
        guard let request = Self.makeRequest(
            server: server, topic: topic, title: title, body: body, priority: priority
        ) else {
            throw NtfyError.invalidURL
        }
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NtfyError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw NtfyError.server(status: http.statusCode)
        }
        return true
    }
}
