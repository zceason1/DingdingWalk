import Foundation

enum DeveloperMenuPolicy {
    static var shouldShowImmediateReminderTest: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}
