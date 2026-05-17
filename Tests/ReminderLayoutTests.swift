import CoreGraphics
import Foundation

func assertRectEqual(_ lhs: CGRect, _ rhs: CGRect, _ message: String) {
    guard lhs.equalTo(rhs) else {
        fputs("FAIL: \(message)\nexpected: \(rhs)\nactual: \(lhs)\n", stderr)
        exit(1)
    }
}

@main
struct ReminderLayoutTests {
    static func main() {
        let visibleFrame = CGRect(x: 100, y: 100, width: 1600, height: 1000)
        let windowSize = CGSize(width: 360, height: 220)

        let centered = ReminderLayout.frame(in: visibleFrame, windowSize: windowSize, style: .center)
        let topRight = ReminderLayout.frame(in: visibleFrame, windowSize: windowSize, style: .topRight)

        assertRectEqual(centered, CGRect(x: 720, y: 490, width: 360, height: 220), "Center reminder frame mismatch")
        assertRectEqual(topRight, CGRect(x: 1308, y: 836, width: 360, height: 220), "Top-right reminder frame mismatch")

        print("ReminderLayoutTests passed")
    }
}
