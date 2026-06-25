import Foundation

func assertNtfyCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct NtfyPusherTests {
    static func main() {
        // generateTopic: 前缀正确、字符集合法、两次调用不同
        let topicA = NtfyPusher.generateTopic()
        let topicB = NtfyPusher.generateTopic()
        assertNtfyCondition(
            topicA.hasPrefix(NtfyPusher.topicPrefix),
            "generated topic should carry the dingding-walk prefix"
        )
        let suffixA = String(topicA.dropFirst(NtfyPusher.topicPrefix.count))
        assertNtfyCondition(suffixA.count == 10, "default topic suffix should be 10 chars")
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789")
        assertNtfyCondition(
            suffixA.allSatisfy { allowed.contains($0) },
            "topic suffix should only use lowercase letters and digits"
        )
        assertNtfyCondition(topicA != topicB, "two generated topics should differ")

        // sanitizeTopic: 去空白、过滤非法字符、保留合法字符
        assertNtfyCondition(
            NtfyPusher.sanitizeTopic("  dingding-walk-xhfjsrjz8o  ") == "dingding-walk-xhfjsrjz8o",
            "sanitize should trim surrounding whitespace"
        )
        assertNtfyCondition(
            NtfyPusher.sanitizeTopic("my topic!@#$/name") == "mytopicname",
            "sanitize should drop characters ntfy does not allow"
        )
        assertNtfyCondition(
            NtfyPusher.sanitizeTopic("Keep_Me-123") == "Keep_Me-123",
            "sanitize should keep letters, digits, dash and underscore"
        )
        assertNtfyCondition(
            NtfyPusher.sanitizeTopic("！！！").isEmpty,
            "sanitize should yield empty string when nothing is allowed"
        )

        // normalizedServer: 去尾斜杠、空值回退默认
        assertNtfyCondition(
            NtfyPusher.normalizedServer("https://ntfy.sh/") == "https://ntfy.sh",
            "trailing slash should be stripped"
        )
        assertNtfyCondition(
            NtfyPusher.normalizedServer("https://ntfy.sh///") == "https://ntfy.sh",
            "multiple trailing slashes should be stripped"
        )
        assertNtfyCondition(
            NtfyPusher.normalizedServer("   ") == NtfyPusher.defaultServer,
            "blank server should fall back to default"
        )

        // qrPayload: 拼接正确、对尾斜杠归一
        assertNtfyCondition(
            NtfyPusher.qrPayload(server: "https://ntfy.sh", topic: "abc") == "https://ntfy.sh/abc",
            "qr payload should join server and topic"
        )
        assertNtfyCondition(
            NtfyPusher.qrPayload(server: "https://ntfy.sh/", topic: "abc") == "https://ntfy.sh/abc",
            "qr payload should normalize trailing slash"
        )

        // encodeHeaderValue: ASCII 原样、中文走 RFC 2047 Base64
        assertNtfyCondition(
            NtfyPusher.encodeHeaderValue("Walk now") == "Walk now",
            "ascii header value should pass through unchanged"
        )
        let encoded = NtfyPusher.encodeHeaderValue("起来走走吧")
        let expected = "=?UTF-8?B?\(Data("起来走走吧".utf8).base64EncodedString())?="
        assertNtfyCondition(
            encoded == expected,
            "non-ascii header value should use RFC 2047 base64 encoding"
        )

        // makeRequest: 方法/URL/头部正确，空 topic 返回 nil，优先级钳制
        let request = NtfyPusher.makeRequest(
            server: "https://ntfy.sh/", topic: " mytopic ",
            title: "提醒", body: "起来走走吧", priority: 9
        )
        assertNtfyCondition(request != nil, "valid input should produce a request")
        assertNtfyCondition(request?.httpMethod == "POST", "request should be POST")
        assertNtfyCondition(
            request?.url?.absoluteString == "https://ntfy.sh/mytopic",
            "request URL should trim topic and join server"
        )
        assertNtfyCondition(
            request?.value(forHTTPHeaderField: "Priority") == "5",
            "priority should be clamped to max 5"
        )
        assertNtfyCondition(
            request?.value(forHTTPHeaderField: "Tags") == "walking",
            "request should carry the walking tag"
        )
        assertNtfyCondition(
            request?.httpBody == Data("起来走走吧".utf8),
            "request body should be UTF-8 encoded message"
        )
        assertNtfyCondition(
            NtfyPusher.makeRequest(server: "https://ntfy.sh", topic: "   ",
                                   title: "t", body: "b", priority: 3) == nil,
            "blank topic should yield no request"
        )

        print("NtfyPusherTests passed")
    }
}
