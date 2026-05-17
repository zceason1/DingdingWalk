import Cocoa

final class WorkRuleEditorWindowController: NSWindowController {
    enum RuleKind {
        case work
        case quiet
    }

    var onSave: ((RepeatingScheduleRule) -> Void)?

    private let frequencyPopup = NSPopUpButton()
    private let weekdayPopup = NSPopUpButton()
    private let anchorDatePicker = NSDatePicker()
    private let startPicker = TimePopoverButton(time: TimeOfDay(hour: 9, minute: 0))
    private let endPicker = TimePopoverButton(time: TimeOfDay(hour: 18, minute: 0))

    private var editingRuleID = UUID()
    private var ruleKind: RuleKind = .work
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        return calendar
    }()

    convenience init(title: String, existingRule: RepeatingScheduleRule?, kind: RuleKind) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        self.init(window: window)
        ruleKind = kind
        window.title = title
        buildUI(existingRule: existingRule)
    }

    private func buildUI(existingRule: RepeatingScheduleRule?) {
        editingRuleID = existingRule?.id ?? UUID()
        configureControls(existingRule: existingRule)

        guard let contentView = window?.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        root.addArrangedSubview(makeFormRow(title: "频率", control: frequencyPopup))
        root.addArrangedSubview(makeFormRow(title: "星期", control: weekdayPopup))
        root.addArrangedSubview(makeFormRow(title: "锚点日期", control: anchorDatePicker))
        root.addArrangedSubview(makeFormRow(title: "开始时间", control: startPicker))
        root.addArrangedSubview(makeFormRow(title: "结束时间", control: endPicker))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 8
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let cancelButton = NSButton(title: "取消", target: self, action: #selector(cancel))
        cancelButton.bezelStyle = .rounded

        let saveButton = NSButton(title: "保存", target: self, action: #selector(saveRule))
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"

        buttonRow.addArrangedSubview(spacer)
        buttonRow.addArrangedSubview(cancelButton)
        buttonRow.addArrangedSubview(saveButton)
        root.addArrangedSubview(buttonRow)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: contentView.topAnchor),
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            root.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    private func configureControls(existingRule: RepeatingScheduleRule?) {
        frequencyPopup.removeAllItems()
        for week in 1...8 {
            let title = week == 1 ? "每周" : "每 \(week) 周"
            frequencyPopup.addItem(withTitle: title)
            frequencyPopup.lastItem?.representedObject = week
        }
        frequencyPopup.selectItem(at: max((existingRule?.frequencyWeeks ?? 1) - 1, 0))

        weekdayPopup.removeAllItems()
        if ruleKind == .quiet {
            weekdayPopup.addItem(withTitle: "每天")
            weekdayPopup.lastItem?.tag = 0
        }
        for weekday in WorkWeekday.allCases {
            weekdayPopup.addItem(withTitle: Self.weekdayTitle(for: weekday))
            weekdayPopup.lastItem?.tag = weekday.rawValue
        }
        weekdayPopup.selectItem(withTag: existingRule?.weekday?.rawValue ?? (ruleKind == .quiet ? 0 : WorkWeekday.monday.rawValue))

        configureDatePicker(anchorDatePicker, elements: [.yearMonthDay], mode: .single)
        if let existingRule,
           let anchorDate = WorkScheduleEvaluator.anchorDateFormatter.date(from: existingRule.anchorDateKey) {
            anchorDatePicker.dateValue = anchorDate
        } else {
            anchorDatePicker.dateValue = calendar.startOfDay(for: Date())
        }

        startPicker.time = existingRule?.range.start ?? TimeOfDay(hour: 9, minute: 0)
        endPicker.time = existingRule?.range.end ?? TimeOfDay(hour: 18, minute: 0)
    }

    private func configureDatePicker(_ picker: NSDatePicker, elements: NSDatePicker.ElementFlags, mode: NSDatePicker.Mode) {
        picker.datePickerElements = elements
        picker.datePickerMode = mode
        picker.datePickerStyle = .textFieldAndStepper
        picker.translatesAutoresizingMaskIntoConstraints = false
        picker.widthAnchor.constraint(equalToConstant: 180).isActive = true
    }

    private func makeFormRow(title: String, control: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        label.alignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 72).isActive = true

        row.addArrangedSubview(label)
        row.addArrangedSubview(control)
        return row
    }

    @objc private func saveRule() {
        let start = startPicker.time
        let end = endPicker.time
        guard start < end else {
            showValidationAlert(message: "结束时间必须晚于开始时间。")
            return
        }

        let frequency = frequencyPopup.selectedItem?.representedObject as? Int ?? 1
        let selectedWeekdayTag = weekdayPopup.selectedTag()
        let weekday: WorkWeekday?
        if ruleKind == .quiet, selectedWeekdayTag == 0 {
            weekday = nil
        } else {
            weekday = WorkWeekday(rawValue: selectedWeekdayTag) ?? .monday
        }
        let rule = RepeatingScheduleRule(
            id: editingRuleID,
            frequencyWeeks: frequency,
            anchorDateKey: WorkScheduleEvaluator.anchorDateFormatter.string(from: anchorDatePicker.dateValue),
            weekday: weekday,
            range: TimeRange(start: start, end: end)
        )
        onSave?(rule)
        dismiss(with: .OK)
    }

    @objc private func cancel() {
        dismiss(with: .cancel)
    }

    private func dismiss(with code: NSApplication.ModalResponse) {
        guard let window else { return }
        if let sheetParent = window.sheetParent {
            sheetParent.endSheet(window, returnCode: code)
        } else {
            window.close()
        }
    }

    private func showValidationAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = "无法保存规则"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")

        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private static func weekdayTitle(for weekday: WorkWeekday) -> String {
        switch weekday {
        case .sunday: return "周日"
        case .monday: return "周一"
        case .tuesday: return "周二"
        case .wednesday: return "周三"
        case .thursday: return "周四"
        case .friday: return "周五"
        case .saturday: return "周六"
        }
    }
}
