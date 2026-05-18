import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct DeveloperMenuPolicyTests {
    static func main() {
        #if DEBUG
        let expected = true
        #else
        let expected = false
        #endif

        assertCondition(
            DeveloperMenuPolicy.shouldShowImmediateReminderTest == expected,
            "immediate reminder test menu should only be visible in DEBUG builds"
        )

        print("DeveloperMenuPolicyTests passed")
    }
}
