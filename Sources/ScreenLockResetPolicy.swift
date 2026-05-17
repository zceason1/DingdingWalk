import Foundation

enum ScreenLockResetPolicy {
    static let minimumElapsedSeconds: TimeInterval = 10

    static func shouldResetTimer(
        elapsedSeconds: TimeInterval,
        resetEnabled: Bool,
        isManuallyPaused: Bool
    ) -> Bool {
        resetEnabled && !isManuallyPaused && elapsedSeconds >= minimumElapsedSeconds
    }
}
