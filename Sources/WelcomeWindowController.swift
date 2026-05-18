import Cocoa

final class WelcomeWindowController: NSWindowController {
    var onFinish: ((Bool) -> Void)?
    var onSkip: (() -> Void)?

    private enum Step: Int, CaseIterable {
        case workSchedule
        case quietAndDays
        case rhythm
        case screenLock
        case summary

        var symbolName: String {
            switch self {
            case .workSchedule: return "sun.max.fill"
            case .quietAndDays: return "cup.and.saucer.fill"
            case .rhythm: return "metronome.fill"
            case .screenLock: return "lock.display"
            case .summary: return "checkmark.seal.fill"
            }
        }
    }

    private let settings = SettingsManager.shared
    private let contentHost = NSView()
    private let dotStack = NSStackView()
    private let backButton = NSButton(title: "上一步", target: nil, action: nil)
    private let nextButton = NSButton(title: "下一步", target: nil, action: nil)
    private let openSettingsButton = NSButton(title: "打开完整设置", target: nil, action: nil)

    private let workStartPicker = TimePopoverButton(time: TimeOfDay(hour: 9, minute: 0))
    private let workEndPicker = TimePopoverButton(time: TimeOfDay(hour: 18, minute: 0))
    private let lunchStartPicker = TimePopoverButton(time: TimeOfDay(hour: 12, minute: 0))
    private let lunchEndPicker = TimePopoverButton(time: TimeOfDay(hour: 13, minute: 0))
    private let workDurationSlider = NSSlider(value: 45, minValue: 1, maxValue: 120, target: nil, action: nil)
    private let breakDurationSlider = NSSlider(value: 60, minValue: 20, maxValue: 900, target: nil, action: nil)
    private let snoozeDurationSlider = NSSlider(value: 5, minValue: 1, maxValue: 30, target: nil, action: nil)
    private let workDurationValueLabel = NSTextField(labelWithString: "")
    private let breakDurationValueLabel = NSTextField(labelWithString: "")
    private let snoozeDurationValueLabel = NSTextField(labelWithString: "")
    private let screenLockBehaviorControl = NSSegmentedControl(
        labels: ScreenLockBehavior.allCases.map(\.title),
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )

    private var weekdayButtons: [NSButton] = []
    private var selectedWorkdays: Set<WorkWeekday> = WorkScheduleConfiguration.doubleWeekendWorkdays
    private var selectedScreenLockBehavior: ScreenLockBehavior = .smart
    private var currentStep: Step = .workSchedule

    convenience init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "欢迎"
        win.isReleasedWhenClosed = false
        win.center()
        self.init(window: win)
        buildUI()
        loadDraftFromSettings()
        renderCurrentStep()
    }

    private func buildUI() {
        guard let win = window else { return }
        let root = NSVisualEffectView(frame: win.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        root.material = UITheme.sidebarMaterial
        root.blendingMode = .behindWindow
        root.state = .active
        win.contentView = root

        let accent = NSView()
        accent.wantsLayer = true
        accent.layer?.backgroundColor = UITheme.accentLine.cgColor
        accent.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(accent)

        let topBar = NSStackView()
        topBar.orientation = .horizontal
        topBar.alignment = .centerY
        topBar.spacing = 10
        topBar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(topBar)

        dotStack.orientation = .horizontal
        dotStack.alignment = .centerY
        dotStack.spacing = 6
        dotStack.translatesAutoresizingMaskIntoConstraints = false

        let topSpacer = NSView()
        topSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let skipButton = NSButton(title: "跳过", target: self, action: #selector(skipOnboarding))
        skipButton.bezelStyle = .inline
        skipButton.font = NSFont.systemFont(ofSize: 12, weight: .medium)

        topBar.addArrangedSubview(dotStack)
        topBar.addArrangedSubview(topSpacer)
        topBar.addArrangedSubview(skipButton)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(contentHost)

        let bottomBar = NSStackView()
        bottomBar.orientation = .horizontal
        bottomBar.alignment = .centerY
        bottomBar.spacing = 10
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(bottomBar)

        backButton.target = self
        backButton.action = #selector(previousStep)
        backButton.bezelStyle = .rounded

        nextButton.target = self
        nextButton.action = #selector(nextStep)
        nextButton.bezelStyle = .rounded
        nextButton.keyEquivalent = "\r"

        openSettingsButton.target = self
        openSettingsButton.action = #selector(finishAndOpenSettings)
        openSettingsButton.bezelStyle = .rounded
        openSettingsButton.isHidden = true

        let bottomSpacer = NSView()
        bottomSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        bottomBar.addArrangedSubview(backButton)
        bottomBar.addArrangedSubview(bottomSpacer)
        bottomBar.addArrangedSubview(openSettingsButton)
        bottomBar.addArrangedSubview(nextButton)

        NSLayoutConstraint.activate([
            accent.topAnchor.constraint(equalTo: root.topAnchor),
            accent.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            accent.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            accent.heightAnchor.constraint(equalToConstant: 6),

            topBar.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
            topBar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            topBar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),

            contentHost.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 10),
            contentHost.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 32),
            contentHost.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -32),
            contentHost.bottomAnchor.constraint(equalTo: bottomBar.topAnchor, constant: -12),

            bottomBar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            bottomBar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),
            bottomBar.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20)
        ])

        configureSliders()
    }

    private func configureSliders() {
        configureSlider(workDurationSlider, action: #selector(changeRhythmSlider))
        configureSlider(breakDurationSlider, action: #selector(changeRhythmSlider))
        configureSlider(snoozeDurationSlider, action: #selector(changeRhythmSlider))
        screenLockBehaviorControl.segmentStyle = .rounded
        screenLockBehaviorControl.target = self
        screenLockBehaviorControl.action = #selector(changeScreenLockBehavior(_:))
        screenLockBehaviorControl.translatesAutoresizingMaskIntoConstraints = false
        screenLockBehaviorControl.widthAnchor.constraint(equalToConstant: 370).isActive = true
        for label in [workDurationValueLabel, breakDurationValueLabel, snoozeDurationValueLabel] {
            label.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
            label.textColor = UITheme.success
            label.alignment = .right
            label.widthAnchor.constraint(equalToConstant: 86).isActive = true
        }
    }

    private func configureSlider(_ slider: NSSlider, action: Selector) {
        slider.target = self
        slider.action = action
        slider.numberOfTickMarks = 0
        slider.allowsTickMarkValuesOnly = false
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 238).isActive = true
    }

    private func loadDraftFromSettings() {
        let configuration = settings.workScheduleConfiguration
        workStartPicker.time = configuration.defaultRange.start
        workEndPicker.time = configuration.defaultRange.end
        selectedWorkdays = configuration.manualWorkdays.isEmpty
            ? WorkScheduleConfiguration.doubleWeekendWorkdays
            : configuration.manualWorkdays

        if let quietRule = configuration.repeatQuietRules.first {
            lunchStartPicker.time = quietRule.range.start
            lunchEndPicker.time = quietRule.range.end
        }

        workDurationSlider.integerValue = settings.workDurationMinutes
        breakDurationSlider.integerValue = settings.breakDurationSeconds
        snoozeDurationSlider.integerValue = settings.snoozeDuration
        selectedScreenLockBehavior = settings.screenLockBehavior
        screenLockBehaviorControl.selectedSegment = selectedScreenLockBehavior.rawValue
        refreshRhythmValueLabels()
    }

    private func renderCurrentStep() {
        contentHost.subviews.forEach { $0.removeFromSuperview() }
        renderDots()

        let content: NSView
        switch currentStep {
        case .workSchedule:
            content = buildWorkScheduleStep()
        case .quietAndDays:
            content = buildQuietAndDaysStep()
        case .rhythm:
            content = buildRhythmStep()
        case .screenLock:
            content = buildScreenLockStep()
        case .summary:
            content = buildSummaryStep()
        }

        content.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(content)
        let centerYConstraint = content.centerYAnchor.constraint(equalTo: contentHost.centerYAnchor)
        centerYConstraint.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(greaterThanOrEqualTo: contentHost.topAnchor),
            content.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            content.bottomAnchor.constraint(lessThanOrEqualTo: contentHost.bottomAnchor),
            centerYConstraint
        ])

        backButton.isHidden = currentStep == .workSchedule
        openSettingsButton.isHidden = currentStep != .summary
        nextButton.title = currentStep == .summary ? "开始使用" : "下一步"
    }

    private func renderDots() {
        dotStack.arrangedSubviews.forEach { view in
            dotStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for step in Step.allCases {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 4
            dot.layer?.backgroundColor = step.rawValue <= currentStep.rawValue
                ? UITheme.success.cgColor
                : NSColor.tertiaryLabelColor.withAlphaComponent(0.28).cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.widthAnchor.constraint(equalToConstant: step == currentStep ? 20 : 8).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
            dotStack.addArrangedSubview(dot)
        }
    }

    private func buildWorkScheduleStep() -> NSView {
        let stack = stepStack(
            symbol: currentStep.symbolName,
            title: "欢迎使用 DingdingWalk",
            subtitle: "先设置每天什么时候需要提醒。"
        )
        stack.addArrangedSubview(card(rows: [
            pickerRow(icon: "sunrise.fill", title: "上班时间", picker: workStartPicker),
            pickerRow(icon: "sunset.fill", title: "下班时间", picker: workEndPicker)
        ]))
        return stack
    }

    private func buildQuietAndDaysStep() -> NSView {
        weekdayButtons.removeAll()
        let stack = stepStack(
            symbol: currentStep.symbolName,
            title: "午休与工作日",
            subtitle: "午休时段不会弹出提醒，工作日默认周一到周五。"
        )
        stack.addArrangedSubview(card(rows: [
            pickerRow(icon: "clock", title: "午休开始", picker: lunchStartPicker),
            pickerRow(icon: "clock.badge.checkmark", title: "午休结束", picker: lunchEndPicker)
        ]))

        let weekdayTitle = label("工作日", size: 13, weight: .semibold, color: .labelColor)
        weekdayTitle.alignment = .center
        stack.addArrangedSubview(weekdayTitle)

        let weekdays = NSStackView()
        weekdays.orientation = .horizontal
        weekdays.alignment = .centerY
        weekdays.spacing = 6
        weekdays.distribution = .equalSpacing
        weekdays.translatesAutoresizingMaskIntoConstraints = false
        weekdays.widthAnchor.constraint(equalToConstant: 338).isActive = true
        for day in [WorkWeekday.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday] {
            let button = NSButton(title: shortWeekdayTitle(day), target: self, action: #selector(toggleWeekday(_:)))
            button.tag = day.rawValue
            button.setButtonType(.momentaryChange)
            weekdayButtons.append(button)
            weekdays.addArrangedSubview(button)
        }
        stack.addArrangedSubview(weekdays)
        refreshWeekdayButtons()
        return stack
    }

    private func buildRhythmStep() -> NSView {
        let stack = stepStack(
            symbol: currentStep.symbolName,
            title: "工作节奏",
            subtitle: "这些设置会直接影响下一轮提醒。"
        )
        stack.addArrangedSubview(rhythmCard(rows: [
            sliderRow(
                icon: "timer",
                title: "工作多久提醒",
                detail: "连续工作达到该时长后弹出起身提醒",
                slider: workDurationSlider,
                valueLabel: workDurationValueLabel
            ),
            sliderRow(
                icon: "cup.and.saucer.fill",
                title: "每次休息多久",
                detail: "确认离开座位后，需要完成的休息倒计时",
                slider: breakDurationSlider,
                valueLabel: breakDurationValueLabel
            ),
            sliderRow(
                icon: "clock.arrow.circlepath",
                title: "稍后提醒间隔",
                detail: "点击稍后提醒后，等待多久再次提醒",
                slider: snoozeDurationSlider,
                valueLabel: snoozeDurationValueLabel
            )
        ]))
        return stack
    }

    private func buildScreenLockStep() -> NSView {
        screenLockBehaviorControl.selectedSegment = selectedScreenLockBehavior.rawValue
        let stack = stepStack(
            symbol: currentStep.symbolName,
            title: "锁屏时怎么处理？",
            subtitle: "默认智能处理，适合离开座位时顺手锁屏的使用方式。"
        )
        stack.addArrangedSubview(screenLockBehaviorControl)
        stack.addArrangedSubview(screenLockInfoCard(for: selectedScreenLockBehavior))
        return stack
    }

    private func buildSummaryStep() -> NSView {
        let stack = stepStack(
            symbol: currentStep.symbolName,
            title: "确认设置",
            subtitle: "确认以下配置后开始在菜单栏运行。"
        )
        stack.addArrangedSubview(card(rows: [
            summaryRow(icon: "calendar", title: "工作日", value: weekdaySummary()),
            summaryRow(icon: "clock.fill", title: "工作时间", value: "\(TimePopoverButton.formatted(workStartPicker.time)) - \(TimePopoverButton.formatted(workEndPicker.time))"),
            summaryRow(icon: "moon.zzz.fill", title: "免提醒", value: "\(TimePopoverButton.formatted(lunchStartPicker.time)) - \(TimePopoverButton.formatted(lunchEndPicker.time))"),
            summaryRow(icon: "metronome.fill", title: "提醒节奏", value: "\(workDurationSlider.integerValue) 分钟 / \(TimerRhythmValues.formattedBreakDuration(breakDurationSlider.integerValue))"),
            summaryRow(icon: "lock.display", title: "锁屏行为", value: selectedScreenLockBehavior.title)
        ]))

        let hint = label("以上设置之后可在「设置」里继续调整。", size: 12, weight: .regular, color: .tertiaryLabelColor)
        hint.alignment = .center
        stack.addArrangedSubview(hint)
        return stack
    }

    private func stepStack(symbol: String, title: String, subtitle: String) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.required, for: .vertical)
        stack.setContentCompressionResistancePriority(.required, for: .vertical)

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 32, weight: .semibold)
        icon.contentTintColor = UITheme.success
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 54).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(icon)

        let titleLabel = label(title, size: 21, weight: .bold, color: .labelColor)
        titleLabel.alignment = .center
        stack.addArrangedSubview(titleLabel)

        let subtitleLabel = label(subtitle, size: 13, weight: .regular, color: .secondaryLabelColor)
        subtitleLabel.alignment = .center
        subtitleLabel.maximumNumberOfLines = 2
        stack.addArrangedSubview(subtitleLabel)

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.heightAnchor.constraint(equalToConstant: 6).isActive = true
        stack.addArrangedSubview(spacer)
        return stack
    }

    private func card(rows: [NSView], width: CGFloat = 360) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 0
        stack.edgeInsets = NSEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setContentHuggingPriority(.required, for: .vertical)
        stack.setContentCompressionResistancePriority(.required, for: .vertical)
        stack.wantsLayer = true
        stack.layer?.backgroundColor = UITheme.panelFillStrong.cgColor
        stack.layer?.cornerRadius = 10
        stack.layer?.borderWidth = 1
        stack.layer?.borderColor = UITheme.panelBorder.cgColor
        stack.widthAnchor.constraint(equalToConstant: width).isActive = true

        for (index, row) in rows.enumerated() {
            row.setContentHuggingPriority(.required, for: .vertical)
            row.setContentCompressionResistancePriority(.required, for: .vertical)
            stack.addArrangedSubview(row)
            if index < rows.count - 1 {
                stack.addArrangedSubview(separator())
            }
        }
        return stack
    }

    private func pickerRow(icon: String, title: String, picker: NSView) -> NSView {
        row(icon: icon, title: title, control: picker)
    }

    private func sliderRow(icon: String, title: String, detail: String, slider: NSSlider, valueLabel: NSTextField) -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(greaterThanOrEqualToConstant: 86).isActive = true

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        iconView.contentTintColor = UITheme.success
        iconView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(iconView)

        let titleLabel = label(title, size: 13, weight: .semibold, color: .labelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        let detailLabel = label(detail, size: 11, weight: .regular, color: .tertiaryLabelColor)
        detailLabel.maximumNumberOfLines = 2
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(detailLabel)

        let control = NSStackView()
        control.orientation = .horizontal
        control.alignment = .centerY
        control.spacing = 8
        control.addArrangedSubview(slider)
        control.addArrangedSubview(valueLabel)
        control.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(control)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            iconView.topAnchor.constraint(equalTo: view.topAnchor, constant: 13),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -14),

            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            detailLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),

            control.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            control.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            control.topAnchor.constraint(equalTo: detailLabel.bottomAnchor, constant: 7),
            control.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -10)
        ])
        return view
    }

    private func screenLockInfoCard(for behavior: ScreenLockBehavior) -> NSStackView {
        let detailLabel = label(behavior.detail, size: 12, weight: .regular, color: .secondaryLabelColor)
        detailLabel.alignment = .center
        detailLabel.maximumNumberOfLines = 3
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        detailLabel.widthAnchor.constraint(equalToConstant: 320).isActive = true
        return card(rows: [
            summaryRow(icon: "lock.display", title: "当前选择", value: behavior.title),
            centeredInfoRow(detailLabel)
        ], width: 370)
    }

    private func centeredInfoRow(_ content: NSView) -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.setContentHuggingPriority(.required, for: .vertical)
        view.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 8),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            content.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -8),
            content.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        return view
    }

    private func summaryRow(icon: String, title: String, value: String) -> NSView {
        let valueLabel = label(value, size: 13, weight: .semibold, color: .labelColor, monospaced: true)
        valueLabel.alignment = .right
        return row(icon: icon, title: title, control: valueLabel)
    }

    private func row(icon: String, title: String, detail: String? = nil, control: NSView) -> NSView {
        let view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentCompressionResistancePriority(.required, for: .vertical)
        view.heightAnchor.constraint(greaterThanOrEqualToConstant: detail == nil ? 36 : 54).isActive = true

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        iconView.contentTintColor = UITheme.success
        iconView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(iconView)

        let titleLabel = label(title, size: 13, weight: .medium, color: .secondaryLabelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        let detailLabel: NSTextField?
        if let detail {
            let label = label(detail, size: 11, weight: .regular, color: .tertiaryLabelColor)
            label.maximumNumberOfLines = 2
            label.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(label)
            detailLabel = label
        } else {
            detailLabel = nil
        }

        control.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(control)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20),
            iconView.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 8),
            iconView.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -8),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -12),

            control.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            control.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            control.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 6),
            control.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -6)
        ])

        if let detailLabel {
            NSLayoutConstraint.activate([
                titleLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
                detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
                detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -12),
                detailLabel.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -10)
            ])
        } else {
            titleLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor).isActive = true
            NSLayoutConstraint.activate([
                titleLabel.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 8),
                titleLabel.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -8)
            ])
        }
        return view
    }

    private func rhythmCard(rows: [NSView]) -> NSStackView {
        card(rows: rows, width: 390)
    }

    private func separator() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.separatorColor.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return view
    }

    private func label(
        _ text: String,
        size: CGFloat,
        weight: NSFont.Weight,
        color: NSColor,
        monospaced: Bool = false
    ) -> NSTextField {
        let tf = NSTextField(wrappingLabelWithString: text)
        tf.font = monospaced
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        tf.textColor = color
        tf.isEditable = false
        tf.isBordered = false
        tf.backgroundColor = .clear
        return tf
    }

    @objc private func nextStep() {
        if currentStep == .summary {
            finish(openSettings: false)
            return
        }
        guard let next = Step(rawValue: currentStep.rawValue + 1) else { return }
        currentStep = next
        renderCurrentStep()
    }

    @objc private func previousStep() {
        guard let previous = Step(rawValue: currentStep.rawValue - 1) else { return }
        currentStep = previous
        renderCurrentStep()
    }

    @objc private func skipOnboarding() {
        settings.hasLaunchedBefore = true
        onSkip?()
        window?.close()
    }

    @objc private func finishAndOpenSettings() {
        finish(openSettings: true)
    }

    private func finish(openSettings: Bool) {
        applyDraftSettings()
        settings.hasLaunchedBefore = true
        onFinish?(openSettings)
        window?.close()
    }

    @objc private func toggleWeekday(_ sender: NSButton) {
        guard let weekday = WorkWeekday(rawValue: sender.tag) else { return }
        selectedWorkdays = OnboardingWeekdaySelection.toggled(weekday, in: selectedWorkdays)
        refreshWeekdayButtons()
    }

    @objc private func changeRhythmSlider() {
        workDurationSlider.integerValue = TimerRhythmScale.work.snappedValue(for: workDurationSlider.integerValue)
        breakDurationSlider.integerValue = TimerRhythmScale.breakDuration.snappedValue(for: breakDurationSlider.integerValue)
        snoozeDurationSlider.integerValue = TimerRhythmScale.snooze.snappedValue(for: snoozeDurationSlider.integerValue)
        refreshRhythmValueLabels()
    }

    @objc private func changeScreenLockBehavior(_ sender: NSSegmentedControl) {
        guard let behavior = ScreenLockBehavior(rawValue: sender.selectedSegment) else { return }
        selectedScreenLockBehavior = behavior
        renderCurrentStep()
    }

    private func refreshWeekdayButtons() {
        for button in weekdayButtons {
            guard let weekday = WorkWeekday(rawValue: button.tag) else { continue }
            configureWeekdayButton(button, selected: selectedWorkdays.contains(weekday))
        }
    }

    private func configureWeekdayButton(_ button: NSButton, selected: Bool) {
        button.state = selected ? .on : .off
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        button.contentTintColor = selected ? .white : .labelColor
        button.translatesAutoresizingMaskIntoConstraints = false
        if button.constraints.first(where: { $0.firstAttribute == .width }) == nil {
            button.widthAnchor.constraint(equalToConstant: 42).isActive = true
        }
        if button.constraints.first(where: { $0.firstAttribute == .height }) == nil {
            button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        }
        button.wantsLayer = true
        button.layer?.cornerRadius = 7
        button.layer?.backgroundColor = selected
            ? UITheme.success.cgColor
            : NSColor.quaternaryLabelColor.withAlphaComponent(0.18).cgColor
    }

    private func refreshRhythmValueLabels() {
        workDurationValueLabel.stringValue = "\(workDurationSlider.integerValue) 分钟"
        breakDurationValueLabel.stringValue = TimerRhythmValues.formattedBreakDuration(breakDurationSlider.integerValue)
        snoozeDurationValueLabel.stringValue = "\(snoozeDurationSlider.integerValue) 分钟"
    }

    private func applyDraftSettings() {
        OnboardingSettingsDraft(
            workStart: workStartPicker.time,
            workEnd: workEndPicker.time,
            lunchStart: lunchStartPicker.time,
            lunchEnd: lunchEndPicker.time,
            workdays: selectedWorkdays,
            workDurationMinutes: workDurationSlider.integerValue,
            breakDurationSeconds: breakDurationSlider.integerValue,
            snoozeDurationMinutes: snoozeDurationSlider.integerValue,
            screenLockBehavior: selectedScreenLockBehavior
        ).apply(to: settings)
    }

    private func weekdaySummary() -> String {
        let ordered = [WorkWeekday.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
        return ordered.filter { selectedWorkdays.contains($0) }.map(shortWeekdayTitle).joined(separator: " ")
    }

    private func shortWeekdayTitle(_ weekday: WorkWeekday) -> String {
        switch weekday {
        case .monday: return "一"
        case .tuesday: return "二"
        case .wednesday: return "三"
        case .thursday: return "四"
        case .friday: return "五"
        case .saturday: return "六"
        case .sunday: return "日"
        }
    }
}
