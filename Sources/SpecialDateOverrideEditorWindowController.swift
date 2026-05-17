import Cocoa

final class SpecialDateOverrideEditorWindowController: NSWindowController {
    var onSave: ((SpecialDateOverride) -> Void)?

    private enum OverrideMode: Int {
        case disableAllReminders = 0
        case customWorkRange = 1
        case customQuietRange = 2
    }

    private let datePicker = NSDatePicker()
    private let nameField = NSTextField(string: "")
    private let modePopup = NSPopUpButton()
    private let startPicker = TimePopoverButton(time: TimeOfDay(hour: 9, minute: 0))
    private let endPicker = TimePopoverButton(time: TimeOfDay(hour: 18, minute: 0))

    private var editingOverrideID = UUID()
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        return calendar
    }()

    convenience init(title: String, existingOverride: SpecialDateOverride?) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 294),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.title = title
        buildUI(existingOverride: existingOverride)
    }

    private func buildUI(existingOverride: SpecialDateOverride?) {
        editingOverrideID = existingOverride?.id ?? UUID()
        configureControls(existingOverride: existingOverride)

        guard let contentView = window?.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        root.addArrangedSubview(makeFormRow(title: "日期", control: datePicker))
        root.addArrangedSubview(makeFormRow(title: "名称", control: nameField))
        root.addArrangedSubview(makeFormRow(title: "模式", control: modePopup))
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

        let saveButton = NSButton(title: "保存", target: self, action: #selector(saveOverride))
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

    private func configureControls(existingOverride: SpecialDateOverride?) {
        configureDatePicker(datePicker, elements: [.yearMonthDay], mode: .single)
        nameField.placeholderString = "例如：客户会议、全天培训"
        nameField.stringValue = existingOverride?.name ?? ""
        nameField.translatesAutoresizingMaskIntoConstraints = false
        nameField.widthAnchor.constraint(equalToConstant: 220).isActive = true

        modePopup.removeAllItems()
        modePopup.addItems(withTitles: ["当天不提醒", "自定义工作时段", "自定义免提醒时段"])
        modePopup.target = self
        modePopup.action = #selector(changeOverrideMode)
        modePopup.translatesAutoresizingMaskIntoConstraints = false
        modePopup.widthAnchor.constraint(equalToConstant: 180).isActive = true

        if let existingOverride,
           let date = WorkScheduleEvaluator.anchorDateFormatter.date(from: existingOverride.dateKey) {
            datePicker.dateValue = date
        } else {
            datePicker.dateValue = calendar.startOfDay(for: Date())
        }

        if let existingOverride, existingOverride.disablesAllReminders {
            modePopup.selectItem(at: OverrideMode.disableAllReminders.rawValue)
            startPicker.time = TimeOfDay(hour: 9, minute: 0)
            endPicker.time = TimeOfDay(hour: 18, minute: 0)
        } else if let workRange = existingOverride?.customWorkRange {
            modePopup.selectItem(at: OverrideMode.customWorkRange.rawValue)
            startPicker.time = workRange.start
            endPicker.time = workRange.end
        } else if let quietRange = existingOverride?.customQuietRange {
            modePopup.selectItem(at: OverrideMode.customQuietRange.rawValue)
            startPicker.time = quietRange.start
            endPicker.time = quietRange.end
        } else {
            modePopup.selectItem(at: OverrideMode.disableAllReminders.rawValue)
            startPicker.time = TimeOfDay(hour: 9, minute: 0)
            endPicker.time = TimeOfDay(hour: 18, minute: 0)
        }

        updateTimePickersEnabled()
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

    @objc private func changeOverrideMode() {
        updateTimePickersEnabled()
    }

    @objc private func saveOverride() {
        let mode = OverrideMode(rawValue: modePopup.indexOfSelectedItem) ?? .disableAllReminders
        let dateKey = WorkScheduleEvaluator.anchorDateFormatter.string(from: datePicker.dateValue)
        let trimmedName = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmedName.isEmpty ? nil : trimmedName

        if mode == .disableAllReminders {
            let override = SpecialDateOverride(
                id: editingOverrideID,
                dateKey: dateKey,
                name: name,
                disablesAllReminders: true,
                customWorkRange: nil,
                customQuietRange: nil
            )
            onSave?(override)
            dismiss(with: .OK)
            return
        }

        let start = startPicker.time
        let end = endPicker.time
        guard start < end else {
            showValidationAlert(message: "结束时间必须晚于开始时间。")
            return
        }

        let range = TimeRange(start: start, end: end)
        let override = SpecialDateOverride(
            id: editingOverrideID,
            dateKey: dateKey,
            name: name,
            disablesAllReminders: false,
            customWorkRange: mode == .customWorkRange ? range : nil,
            customQuietRange: mode == .customQuietRange ? range : nil
        )
        onSave?(override)
        dismiss(with: .OK)
    }

    @objc private func cancel() {
        dismiss(with: .cancel)
    }

    private func updateTimePickersEnabled() {
        let isEnabled = modePopup.indexOfSelectedItem != OverrideMode.disableAllReminders.rawValue
        startPicker.isEnabled = isEnabled
        endPicker.isEnabled = isEnabled
        startPicker.alphaValue = isEnabled ? 1.0 : 0.5
        endPicker.alphaValue = isEnabled ? 1.0 : 0.5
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
        alert.messageText = "无法保存覆盖规则"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")

        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

}
