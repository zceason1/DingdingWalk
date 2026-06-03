import Cocoa
import Foundation

func assertCondition(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

func collectTextValues(in view: NSView) -> [String] {
    var values: [String] = []
    if let textField = view as? NSTextField {
        values.append(textField.stringValue)
    }
    for subview in view.subviews {
        values.append(contentsOf: collectTextValues(in: subview))
    }
    return values
}

func count(of target: String, in values: [String]) -> Int {
    values.filter { $0 == target }.count
}

@main
struct SettingsWindowTimerRhythmSliderLabelsTests {
    static func main() {
        _ = NSApplication.shared

        let settings = SettingsManager.shared
        let originalMode = settings.timerRhythmMode
        let originalWorkMinutes = settings.workDurationMinutes
        let originalBreakSeconds = settings.breakDurationSeconds
        let originalSnoozeMinutes = settings.snoozeDuration
        let originalCustomValues = settings.customTimerRhythmValues
        defer {
            settings.timerRhythmMode = originalMode
            settings.workDurationMinutes = originalWorkMinutes
            settings.breakDurationSeconds = originalBreakSeconds
            settings.snoozeDuration = originalSnoozeMinutes
            settings.customTimerRhythmValues = originalCustomValues
        }

        settings.timerRhythmMode = .custom
        settings.workDurationMinutes = 45
        settings.breakDurationSeconds = 60
        settings.snoozeDuration = 5
        settings.customTimerRhythmValues = TimerRhythmValues(
            workMinutes: 45,
            breakSeconds: 60,
            snoozeMinutes: 5
        )

        let controller = SettingsWindowController()
        controller.showTab(.general)

        guard let contentView = controller.window?.contentView else {
            fputs("FAIL: settings window should have a content view\n", stderr)
            exit(1)
        }

        let textValues = collectTextValues(in: contentView)
        let hiddenTickLabels = ["60", "90", "1分钟", "3分钟", "5分钟", "10分钟", "5", "10", "15"]
        let foundIntermediateLabels = hiddenTickLabels.filter(textValues.contains)

        assertCondition(textValues.contains("工作时长"), "general tab should render timer rhythm controls")
        assertCondition(
            textValues.contains("120") && textValues.contains("20秒") && textValues.contains("15分钟"),
            "timer rhythm sliders should keep visible range boundary labels"
        )
        assertCondition(
            count(of: "1", in: textValues) == 2 && count(of: "30", in: textValues) == 1,
            "timer rhythm sliders should keep only the min/max labels for work and snooze ranges"
        )
        assertCondition(
            foundIntermediateLabels.isEmpty,
            "timer rhythm sliders should not show intermediate bottom tick value labels, found \(foundIntermediateLabels)"
        )

        controller.close()
        print("SettingsWindowTimerRhythmSliderLabelsTests passed")
    }
}
