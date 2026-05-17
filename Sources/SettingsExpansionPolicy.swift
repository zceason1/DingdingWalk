import Foundation

enum SettingsExpansionEvent {
    case weekdaySelectionSaved
    case tabChanged
    case windowClosed
}

enum SettingsExpansionPolicy {
    static func shouldCollapseQuietWeekdayPicker(after event: SettingsExpansionEvent) -> Bool {
        event == .tabChanged || event == .windowClosed
    }
}
