import CoreGraphics
import Foundation

class IdleDetector {
    static let shared = IdleDetector()

    // 取鼠标移动、键盘、滚轮中最近一次事件时间，取最小值作为实际空闲时长
    func secondsIdle() -> TimeInterval {
        let types: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]
        return types
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .min() ?? 0
    }
}
