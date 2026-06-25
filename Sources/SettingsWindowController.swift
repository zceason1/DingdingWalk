import Cocoa
import CoreImage

enum SettingsTab: Int {
    case stats = 0
    case general = 1
    case reminder = 2
    case workArrangement = 3
    case about = 4
}

final class SettingsWindowController: NSWindowController {
    private static let windowSize = NSSize(width: 760, height: 640)
    private static let contentHorizontalInset: CGFloat = 8
    private static let rhythmSliderWidth: CGFloat = 300

    var onSettingsChanged: (() -> Void)?
    var onHolidayRefreshRequested: (() async -> String)?
    var onTemporaryRunTodayRequested: (() -> Void)?
    var currentStatusProvider: (() -> String)?
    var onStatsRequested: (() -> Void)?
    var onAboutRequested: (() -> Void)?
    var onResetCurrentTimerRequested: (() -> Void)?
    var onOnboardingRequested: (() -> Void)?
    var onReminderPreviewRequested: (() -> Void)?

    private final class FlippedContentView: NSView {
        override var isFlipped: Bool { true }
    }

    private let settings = SettingsManager.shared
    private let workdayCalendar = ChinaWorkdayCalendar()
    private let scheduleCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ChinaWorkdayCalendar.chinaTimeZone
        return calendar
    }()

    private let tabControl = NSSegmentedControl(
        labels: ["统计", "通用", "提醒", "工作安排", "关于"],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let statusBarLabel = NSTextField(labelWithString: "")
    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    private let customDurationField = NSTextField(string: "")
    private let breakDurationField = NSTextField(string: "")
    private let snoozeDurationField = NSTextField(string: "")
    private let workDurationSlider = NSSlider(value: 45, minValue: 15, maxValue: 120, target: nil, action: nil)
    private let breakDurationSlider = NSSlider(value: 60, minValue: 30, maxValue: 900, target: nil, action: nil)
    private let snoozeDurationSlider = NSSlider(value: 5, minValue: 1, maxValue: 30, target: nil, action: nil)
    private let rhythmPresetControl = NSSegmentedControl(
        labels: TimerRhythmPreset.selectablePresets.map(\.title),
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let screenLockBehaviorControl = NSSegmentedControl(
        labels: ScreenLockBehavior.allCases.map(\.title),
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let workdayToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let reminderStylePopup = NSPopUpButton()
    private let screenModePopup = NSPopUpButton()
    private let fixedScreenPopup = NSPopUpButton()
    private let retryCountControl = NSSegmentedControl(
        labels: ["1 次", "2 次", "3 次", "5 次", "一直"],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let holidayStatusLabel = NSTextField(labelWithString: "使用内置节假日数据。")
    private let temporaryRunButton = NSButton(title: "今天临时启用提醒", target: nil, action: nil)
    private let workHoursToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let defaultWorkStartPicker = TimePopoverButton(time: TimeOfDay(hour: 9, minute: 0))
    private let defaultWorkEndPicker = TimePopoverButton(time: TimeOfDay(hour: 18, minute: 0))

    private let ntfyToggle = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let ntfyTopicField = NSTextField(string: "")
    private let ntfyMessageField = NSTextField(string: "")
    private let ntfyServerField = NSTextField(string: "")
    private let ntfyPriorityPopup = NSPopUpButton()
    private let ntfyPusher = NtfyPusher()
    private var ntfyAdvancedExpanded = false

    private var selectedTab: SettingsTab = .stats
    private var activeSheetController: NSWindowController?
    private var lastNonWorkdayBannerVisible = false
    private var embeddedStatsTodayLabel: NSTextField?
    private var embeddedStatsStreakLabel: NSTextField?
    private var embeddedStatsTotalLabel: NSTextField?
    private var embeddedStatsResponseLabel: NSTextField?
    private var embeddedStatsResponseDescLabel: NSTextField?
    private var embeddedStatsResponseBar: NSProgressIndicator?
    private var embeddedStatsChartView: BarChartView?
    private var embeddedStatsResetButton: NSButton?
    private var lastEmbeddedStatsSignature = ""
    private var expandedQuietRuleID: UUID?
    private var timerRhythmDraft: TimerRhythmDraft?
    private var rhythmSliderCommitTimer: Timer?
    private var countdownResetPromptTimer: Timer?
    private var isShowingCountdownResetPrompt = false

    convenience init() {
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.windowSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "设置"
        win.isReleasedWhenClosed = false
        win.setContentSize(Self.windowSize)
        win.contentMinSize = Self.windowSize
        win.contentMaxSize = Self.windowSize
        win.center()
        self.init(window: win)
        win.delegate = self
        buildUI()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(statsDidReset),
            name: .dingdingWalkStatsDidReset,
            object: nil
        )
        reloadFromSettings(preserveScroll: false)
        startStatusTimer()
    }

    override func showWindow(_ sender: Any?) {
        reloadFromSettings(preserveScroll: false)
        super.showWindow(sender)
        if selectedTab == .stats {
            refreshEmbeddedStats()
        }
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showTab(_ tab: SettingsTab) {
        selectedTab = tab
        tabControl.selectedSegment = tab.rawValue
        showWindow(nil)
    }

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        let root = NSVisualEffectView(frame: contentView.bounds)
        root.autoresizingMask = [.width, .height]
        root.material = UITheme.sidebarMaterial
        root.blendingMode = .behindWindow
        root.state = .active
        contentView.addSubview(root)

        let accent = NSView()
        accent.wantsLayer = true
        accent.layer?.backgroundColor = UITheme.accentLine.cgColor
        accent.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(accent)

        let badge = label("SETTINGS", size: 11, weight: .semibold, color: UITheme.success, monospaced: true)
        badge.alignment = .center
        badge.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(badge)

        tabControl.segmentStyle = .rounded
        tabControl.selectedSegment = selectedTab.rawValue
        tabControl.target = self
        tabControl.action = #selector(changeTab(_:))
        tabControl.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(tabControl)

        statusBarLabel.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
        statusBarLabel.textColor = UITheme.success
        statusBarLabel.alignment = .center
        statusBarLabel.lineBreakMode = .byTruncatingTail
        statusBarLabel.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(statusBarLabel)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        root.addSubview(scrollView)

        let documentView = FlippedContentView(frame: NSRect(x: 0, y: 0, width: 720, height: 500))
        documentView.autoresizesSubviews = false
        scrollView.documentView = documentView

        contentStack.orientation = .vertical
        contentStack.alignment = .width
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(contentStack)

        configureControls()

        NSLayoutConstraint.activate([
            accent.topAnchor.constraint(equalTo: root.topAnchor),
            accent.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            accent.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            accent.heightAnchor.constraint(equalToConstant: 6),

            badge.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
            badge.centerXAnchor.constraint(equalTo: root.centerXAnchor),

            tabControl.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 14),
            tabControl.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            tabControl.widthAnchor.constraint(equalToConstant: 320),

            statusBarLabel.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 12),
            statusBarLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            statusBarLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),

            scrollView.topAnchor.constraint(equalTo: statusBarLabel.bottomAnchor, constant: 18),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),

            contentStack.topAnchor.constraint(equalTo: documentView.topAnchor, constant: 4),
            contentStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor, constant: Self.contentHorizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor, constant: -Self.contentHorizontalInset),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: documentView.bottomAnchor, constant: -4)
        ])
    }

    private func configureControls() {
        rhythmPresetControl.segmentStyle = .rounded
        rhythmPresetControl.target = self
        rhythmPresetControl.action = #selector(changeTimerRhythmPreset(_:))
        rhythmPresetControl.translatesAutoresizingMaskIntoConstraints = false
        rhythmPresetControl.widthAnchor.constraint(equalToConstant: 360).isActive = true

        configureRhythmValueField(customDurationField, placeholder: "45 分钟")
        configureRhythmValueField(breakDurationField, placeholder: "1 分钟")
        configureRhythmValueField(snoozeDurationField, placeholder: "5 分钟")

        screenLockBehaviorControl.segmentStyle = .rounded
        screenLockBehaviorControl.target = self
        screenLockBehaviorControl.action = #selector(changeScreenLockBehavior(_:))
        screenLockBehaviorControl.translatesAutoresizingMaskIntoConstraints = false
        screenLockBehaviorControl.widthAnchor.constraint(equalToConstant: 340).isActive = true

        configureRhythmSlider(
            workDurationSlider,
            min: Double(TimerRhythmScale.work.minimum),
            max: Double(TimerRhythmScale.work.maximum),
            tickMarks: TimerRhythmScale.work.tickCount,
            action: #selector(changeWorkDurationSlider)
        )
        configureRhythmSlider(
            breakDurationSlider,
            min: Double(TimerRhythmScale.breakDuration.minimum),
            max: Double(TimerRhythmScale.breakDuration.maximum),
            tickMarks: TimerRhythmScale.breakDuration.tickCount,
            action: #selector(changeBreakDurationSlider)
        )
        configureRhythmSlider(
            snoozeDurationSlider,
            min: Double(TimerRhythmScale.snooze.minimum),
            max: Double(TimerRhythmScale.snooze.maximum),
            tickMarks: TimerRhythmScale.snooze.tickCount,
            action: #selector(changeSnoozeDurationSlider)
        )

        workdayToggle.target = self
        workdayToggle.action = #selector(toggleWorkdayMode)
        workdayToggle.translatesAutoresizingMaskIntoConstraints = false
        workdayToggle.widthAnchor.constraint(equalToConstant: 18).isActive = true
        workdayToggle.heightAnchor.constraint(equalToConstant: 18).isActive = true

        workHoursToggle.target = self
        workHoursToggle.action = #selector(toggleWorkHours)
        workHoursToggle.translatesAutoresizingMaskIntoConstraints = false
        workHoursToggle.widthAnchor.constraint(equalToConstant: 18).isActive = true
        workHoursToggle.heightAnchor.constraint(equalToConstant: 18).isActive = true

        defaultWorkStartPicker.onTimeChanged = { [weak self] time in
            self?.updateDefaultWorkRange(start: time, end: nil)
        }

        defaultWorkEndPicker.onTimeChanged = { [weak self] time in
            self?.updateDefaultWorkRange(start: nil, end: time)
        }

        if reminderStylePopup.numberOfItems == 0 {
            reminderStylePopup.addItems(withTitles: ["居中提醒", "右上角提醒"])
        }
        reminderStylePopup.target = self
        reminderStylePopup.action = #selector(changeReminderStyle)
        reminderStylePopup.translatesAutoresizingMaskIntoConstraints = false
        reminderStylePopup.widthAnchor.constraint(equalToConstant: 180).isActive = true

        if screenModePopup.numberOfItems == 0 {
            screenModePopup.addItems(withTitles: ["跟随鼠标所在屏幕", "固定显示屏幕"])
        }
        screenModePopup.target = self
        screenModePopup.action = #selector(changeScreenMode)
        screenModePopup.translatesAutoresizingMaskIntoConstraints = false
        screenModePopup.widthAnchor.constraint(equalToConstant: 180).isActive = true

        fixedScreenPopup.target = self
        fixedScreenPopup.action = #selector(changeFixedScreen)
        fixedScreenPopup.translatesAutoresizingMaskIntoConstraints = false
        fixedScreenPopup.widthAnchor.constraint(equalToConstant: 220).isActive = true

        retryCountControl.segmentStyle = .rounded
        retryCountControl.target = self
        retryCountControl.action = #selector(changeRetryCount(_:))
        retryCountControl.translatesAutoresizingMaskIntoConstraints = false
        retryCountControl.widthAnchor.constraint(equalToConstant: 260).isActive = true

        holidayStatusLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        holidayStatusLabel.textColor = .tertiaryLabelColor
        holidayStatusLabel.lineBreakMode = .byWordWrapping
        holidayStatusLabel.maximumNumberOfLines = 2
        holidayStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        holidayStatusLabel.widthAnchor.constraint(equalToConstant: 180).isActive = true

        temporaryRunButton.bezelStyle = .rounded
        temporaryRunButton.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        temporaryRunButton.target = self
        temporaryRunButton.action = #selector(enableTemporaryRunToday)
        temporaryRunButton.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureRhythmSlider(_ slider: NSSlider, min: Double, max: Double, tickMarks: Int, action: Selector) {
        slider.minValue = min
        slider.maxValue = max
        slider.numberOfTickMarks = tickMarks
        slider.allowsTickMarkValuesOnly = false
        slider.tickMarkPosition = .below
        slider.isContinuous = true
        slider.target = self
        slider.action = action
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: Self.rhythmSliderWidth).isActive = true
    }

    private func configureRhythmValueField(_ field: NSTextField, placeholder: String) {
        field.placeholderString = placeholder
        field.alignment = .center
        field.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        field.isEditable = false
        field.isBordered = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        field.textColor = UITheme.success
        field.wantsLayer = true
        field.layer?.cornerRadius = 7
        field.layer?.borderWidth = 0
        field.layer?.borderColor = nil
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 96).isActive = true
        field.heightAnchor.constraint(equalToConstant: 24).isActive = true
    }

    private func reloadFromSettings(preserveScroll: Bool = true) {
        let scheduleConfiguration = settings.workScheduleConfiguration
        timerRhythmDraft = TimerRhythmDraft(
            selectedMode: settings.timerRhythmMode,
            savedCustomValues: settings.customTimerRhythmValues,
            currentValues: currentTimerValues()
        )
        customDurationField.stringValue = TimerRhythmValues.formattedMinuteDuration(settings.workDurationMinutes)
        breakDurationField.stringValue = TimerRhythmValues.formattedBreakDuration(settings.breakDurationSeconds)
        snoozeDurationField.stringValue = TimerRhythmValues.formattedMinuteDuration(settings.snoozeDuration)
        screenLockBehaviorControl.selectedSegment = settings.screenLockBehavior.rawValue
        syncTimerRhythmPresetControl()
        workdayToggle.state = scheduleConfiguration.workdayModeEnabled ? .on : .off
        workHoursToggle.state = scheduleConfiguration.workHoursEnabled ? .on : .off
        defaultWorkStartPicker.time = scheduleConfiguration.defaultRange.start
        defaultWorkEndPicker.time = scheduleConfiguration.defaultRange.end
        defaultWorkStartPicker.isEnabled = scheduleConfiguration.workHoursEnabled
        defaultWorkEndPicker.isEnabled = scheduleConfiguration.workHoursEnabled
        defaultWorkStartPicker.alphaValue = scheduleConfiguration.workHoursEnabled ? 1.0 : 0.5
        defaultWorkEndPicker.alphaValue = scheduleConfiguration.workHoursEnabled ? 1.0 : 0.5
        reminderStylePopup.selectItem(at: settings.reminderStyle == .center ? 0 : 1)
        screenModePopup.selectItem(at: settings.screenSelectionMode == .followMouse ? 0 : 1)
        retryCountControl.selectedSegment = selectedRetryCountSegment(for: settings.maxRetryCount)
        reloadFixedScreens()
        updateFixedScreenVisibility()
        updateHint()
        tabControl.selectedSegment = selectedTab.rawValue
        lastNonWorkdayBannerVisible = isNonWorkdayState(currentWorkScheduleState())
        refreshLiveStatus()
        rebuildContent(preserveScroll: preserveScroll)
    }

    private func reloadFixedScreens() {
        fixedScreenPopup.removeAllItems()
        let screens = NSScreen.screens
        for screen in screens {
            fixedScreenPopup.addItem(withTitle: screen.localizedName)
            fixedScreenPopup.lastItem?.representedObject = screenIdentifier(for: screen)
        }

        if let fixedIdentifier = settings.fixedScreenIdentifier,
           let index = screens.firstIndex(where: { screenIdentifier(for: $0) == fixedIdentifier }) {
            fixedScreenPopup.selectItem(at: index)
        } else if !screens.isEmpty {
            fixedScreenPopup.selectItem(at: 0)
        }
    }

    private func updateFixedScreenVisibility() {
        let shouldEnable = settings.screenSelectionMode == .fixedScreen
        fixedScreenPopup.isEnabled = shouldEnable
        fixedScreenPopup.alphaValue = shouldEnable ? 1.0 : 0.65
    }

    private func updateHint() {
        let tooltip = settings.screenSelectionMode == .followMouse
            ? "提醒会显示在当前鼠标所在的屏幕上。"
            : "提醒会固定显示在所选屏幕上，若该屏幕不可用会自动回退到主屏幕。"
        screenModePopup.toolTip = tooltip
        fixedScreenPopup.toolTip = tooltip
    }

    @objc private func changeTab(_ sender: NSSegmentedControl) {
        if SettingsExpansionPolicy.shouldCollapseQuietWeekdayPicker(after: .tabChanged) {
            expandedQuietRuleID = nil
        }
        selectedTab = SettingsTab(rawValue: sender.selectedSegment) ?? .general
        rebuildContent(preserveScroll: false)
    }

    private func rebuildContent(preserveScroll: Bool = true) {
        let previousScrollOrigin = scrollView.contentView.bounds.origin
        for view in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        clearEmbeddedStatsReferences()

        switch selectedTab {
        case .stats:
            buildStatsTab()
        case .general:
            buildGeneralTab()
        case .reminder:
            buildReminderTab()
        case .workArrangement:
            buildWorkArrangementTab()
        case .about:
            buildAboutTab()
        }

        layoutSettingsContent(preserveScroll: preserveScroll, previousOrigin: previousScrollOrigin)
        DispatchQueue.main.async { [weak self] in
            self?.layoutSettingsContent(preserveScroll: preserveScroll, previousOrigin: previousScrollOrigin)
        }
    }

    private func layoutSettingsContent(preserveScroll: Bool = true, previousOrigin: NSPoint = .zero) {
        resizeSettingsDocumentToFixedWidth()
        let origin = preserveScroll ? clampedScrollOrigin(previousOrigin) : .zero
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func clampedScrollOrigin(_ origin: NSPoint) -> NSPoint {
        guard let documentView = scrollView.documentView else { return .zero }
        let clipSize = scrollView.contentView.bounds.size
        let maxX = max(0, documentView.bounds.width - clipSize.width)
        let maxY = max(0, documentView.bounds.height - clipSize.height)
        return NSPoint(
            x: min(max(0, origin.x), maxX),
            y: min(max(0, origin.y), maxY)
        )
    }

    private func resizeSettingsDocumentToFixedWidth() {
        guard let documentView = scrollView.documentView else { return }

        scrollView.layoutSubtreeIfNeeded()
        documentView.layoutSubtreeIfNeeded()
        var clipSize = scrollView.contentView.bounds.size
        if clipSize.width <= 0 {
            let fallbackWidth = Self.windowSize.width - 40
            clipSize = NSSize(width: fallbackWidth, height: max(0, Self.windowSize.height - 140))
        }
        let contentHeight = contentStack.fittingSize.height + 8
        let documentHeight = max(clipSize.height, contentHeight)

        documentView.setFrameSize(NSSize(width: clipSize.width, height: documentHeight))
    }

    private func buildStatsTab() {
        let card = makeSectionCard(title: "统计", description: "直接查看今日活动、响应率、连续活跃和最近 7 天节奏。")

        let metricsRow = NSStackView()
        metricsRow.orientation = .horizontal
        metricsRow.alignment = .height
        metricsRow.distribution = .fillEqually
        metricsRow.spacing = 10
        metricsRow.translatesAutoresizingMaskIntoConstraints = false
        metricsRow.heightAnchor.constraint(equalToConstant: 86).isActive = true

        let (todayCard, todayLabel) = makeStatsMetricCard(title: "今日活动", unit: "次", color: UITheme.success)
        let (streakCard, streakLabel) = makeStatsMetricCard(title: "连续活跃", unit: "天", color: UITheme.warning)
        let (totalCard, totalLabel) = makeStatsMetricCard(title: "今日时长", unit: "分钟", color: .systemBlue)
        metricsRow.addArrangedSubview(todayCard)
        metricsRow.addArrangedSubview(streakCard)
        metricsRow.addArrangedSubview(totalCard)
        embeddedStatsTodayLabel = todayLabel
        embeddedStatsStreakLabel = streakLabel
        embeddedStatsTotalLabel = totalLabel
        appendSectionContent(metricsRow, to: card)

        let responsePanel = makeStatsResponsePanel()
        responsePanel.heightAnchor.constraint(equalToConstant: 76).isActive = true
        appendSectionContent(responsePanel, to: card)

        let chartPanel = makeStatsChartPanel()
        chartPanel.heightAnchor.constraint(equalToConstant: 190).isActive = true
        appendSectionContent(chartPanel, to: card)

        let resetButton = NSButton(title: "清空统计...", target: self, action: #selector(confirmResetStats))
        let resetRow = makeActionRow(
            icon: "trash",
            title: "清空统计数据",
            button: resetButton,
            detail: "清除今日和历史统计记录，并从 0 重新开始计算"
        )
        embeddedStatsResetButton = resetButton
        appendSectionContent(resetRow, to: card)

        addContentView(card)
        refreshEmbeddedStats()
    }

    private func clearEmbeddedStatsReferences() {
        embeddedStatsTodayLabel = nil
        embeddedStatsStreakLabel = nil
        embeddedStatsTotalLabel = nil
        embeddedStatsResponseLabel = nil
        embeddedStatsResponseDescLabel = nil
        embeddedStatsResponseBar = nil
        embeddedStatsChartView = nil
        embeddedStatsResetButton = nil
        lastEmbeddedStatsSignature = ""
    }

    private func buildGeneralTab() {
        let card = makeSectionCard(
            title: "计时与休息",
            description: "固定预设用于快速切换；自定义模式下直接调节，变动会立即保存。"
        )

        syncTimerRhythmPresetControl()
        appendSectionContent(
            makeRow(
                icon: "slider.horizontal.3",
                title: "节奏预设",
                detail: selectedTimerRhythmMode().detail,
                control: rhythmPresetControl
            ),
            to: card
        )

        if selectedTimerRhythmMode() == .custom {
            syncTimerFieldsFromDraft()
            let durationRow = makeTimerRhythmSliderRow(
                icon: "timer",
                title: "工作时长",
                detail: "调整后立即保存，必要时提示是否重置倒计时",
                valueField: customDurationField,
                slider: workDurationSlider,
                boundaryLabels: TimerRhythmScale.work.boundaryTickLabels
            )
            appendSectionContent(durationRow, to: card)

            let breakRow = makeTimerRhythmSliderRow(
                icon: "cup.and.saucer.fill",
                title: "正式休息时长",
                detail: "调整后立即保存，用于休息中的倒计时",
                valueField: breakDurationField,
                slider: breakDurationSlider,
                boundaryLabels: TimerRhythmScale.breakDuration.boundaryTickLabels
            )
            appendSectionContent(breakRow, to: card)

            let snoozeRow = makeTimerRhythmSliderRow(
                icon: "clock.arrow.circlepath",
                title: "临时工作间隔",
                detail: "调整后立即保存，用于“临时工作”和“稍后提醒”",
                valueField: snoozeDurationField,
                slider: snoozeDurationSlider,
                boundaryLabels: TimerRhythmScale.snooze.boundaryTickLabels
            )
            appendSectionContent(snoozeRow, to: card)

        } else {
            appendSectionContent(makeRhythmSummaryRow(), to: card)
        }

        appendSectionContent(
            makeRow(
                icon: "lock.display",
                title: "锁屏行为",
                detail: settings.screenLockBehavior.detail,
                control: screenLockBehaviorControl
            ),
            to: card
        )
        addContentView(card)

    }

    private func makeRhythmSummaryRow() -> NSView {
        return makeRow(
            icon: "clock.badge",
            title: rhythmSummaryText(),
            detail: "如需微调，请在上方切换到“自定义”",
            control: makePresetSummaryBadge()
        )
    }

    private func makePresetSummaryBadge() -> NSView {
        let badge = label("固定预设", size: 12, weight: .semibold, color: .secondaryLabelColor)
        badge.alignment = .center
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.widthAnchor.constraint(equalToConstant: 72).isActive = true
        return badge
    }

    private func makeTimerRhythmSliderRow(
        icon: String,
        title: String,
        detail: String,
        valueField: NSTextField,
        slider: NSSlider,
        boundaryLabels: [String]
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.wantsLayer = true
        row.layer?.backgroundColor = UITheme.panelFill.cgColor
        row.layer?.cornerRadius = 16
        row.layer?.borderWidth = 1
        row.layer?.borderColor = UITheme.panelBorder.cgColor

        let iconView = makeIconView(icon)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        row.addSubview(iconView)

        let titleLabel = label(title, size: 13, weight: .semibold, color: .labelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(titleLabel)

        row.addSubview(valueField)

        let detailLabel = label(detail, size: 12, weight: .regular, color: .secondaryLabelColor)
        detailLabel.maximumNumberOfLines = 2
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(detailLabel)

        let tickRow = NSStackView()
        tickRow.orientation = .horizontal
        tickRow.alignment = .centerY
        tickRow.distribution = .fillEqually
        tickRow.translatesAutoresizingMaskIntoConstraints = false
        tickRow.widthAnchor.constraint(equalToConstant: Self.rhythmSliderWidth).isActive = true
        for text in boundaryLabels {
            let tickLabel = label(text, size: 10, weight: .medium, color: .tertiaryLabelColor)
            tickLabel.alignment = text == boundaryLabels.first ? .left : .right
            tickLabel.translatesAutoresizingMaskIntoConstraints = false
            tickRow.addArrangedSubview(tickLabel)
        }
        row.addSubview(slider)
        row.addSubview(tickRow)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 104),

            iconView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            iconView.topAnchor.constraint(equalTo: titleLabel.topAnchor, constant: 1),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: valueField.leadingAnchor, constant: -10),

            valueField.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            valueField.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),

            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),

            slider.topAnchor.constraint(equalTo: detailLabel.bottomAnchor, constant: 10),
            slider.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.leadingAnchor),
            slider.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),

            tickRow.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 0),
            tickRow.trailingAnchor.constraint(equalTo: slider.trailingAnchor),
            tickRow.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -12)
        ])

        return row
    }

    private func buildReminderTab() {
        let card = makeSectionCard(title: "提醒方式", description: "提醒位置和多屏显示策略会立即影响后续提醒；无论居中还是右上角弹窗，都会显示“我现在去走走”和“在忙，稍后提醒我”两个按钮。")

        let reminderRow = makeRow(
            icon: "bell.badge",
            title: "提醒位置",
            detail: "选择提醒弹窗的落点样式",
            control: reminderStylePopup
        )
        appendSectionContent(reminderRow, to: card)

        let screenModeRow = makeRow(
            icon: "display.2",
            title: "显示屏幕策略",
            detail: "跟随当前操作屏幕，或固定到一块显示器",
            control: screenModePopup
        )
        appendSectionContent(screenModeRow, to: card)

        let fixedScreenDetail = settings.screenSelectionMode == .fixedScreen
            ? "选择提醒固定显示的屏幕"
            : "启用固定显示屏幕后可选"
        let fixedScreenRow = makeRow(
            icon: "macwindow.on.rectangle",
            title: "固定显示屏幕",
            detail: fixedScreenDetail,
            control: fixedScreenPopup
        )
        appendSectionContent(fixedScreenRow, to: card)

        let retryRow = makeRow(
            icon: "bell.and.waves.left.and.right",
            title: "最多重复提醒次数",
            detail: retryCountDetail(settings.maxRetryCount),
            control: retryCountControl
        )
        appendSectionContent(retryRow, to: card)

        let previewButton = NSButton(title: "预览提醒", target: self, action: #selector(previewReminder))
        let previewRow = makeActionRow(
            icon: "eye",
            title: "预览提醒",
            button: previewButton,
            detail: "查看当前提醒样式，不影响计时和统计数据"
        )
        appendSectionContent(previewRow, to: card)

        addContentView(card)
        addContentView(buildNtfyCard())
    }

    private func buildWorkArrangementTab() {
        addContentView(buildWorkdayRulesCard())
        addContentView(buildWorkdayAndTimeCard())
        addContentView(buildSpecialDateOverridesCard())
    }

    private func buildAboutTab() {
        let card = makeSectionCard(title: "关于", description: "查看应用说明和当前产品定位。")

        let aboutButton = NSButton(title: "查看关于信息", target: self, action: #selector(openAbout))
        let aboutRow = makeActionRow(
            icon: "info.circle",
            title: "关于 DingdingWalk",
            button: aboutButton,
            detail: "打开关于弹窗，查看应用介绍"
        )
        appendSectionContent(aboutRow, to: card)

        let onboardingButton = NSButton(title: "打开", target: self, action: #selector(openOnboarding))
        let onboardingRow = makeActionRow(
            icon: "wand.and.stars",
            title: "设置引导",
            button: onboardingButton,
            detail: "重新打开首次设置引导"
        )
        appendSectionContent(onboardingRow, to: card)
        addContentView(card)
    }

    // MARK: - 手机推送（ntfy）

    private func buildNtfyCard() -> NSView {
        let card = makeSectionCard(
            title: "手机推送",
            description: "提醒站立时，顺手推一条到手机。基于 ntfy，免注册。"
        )

        ntfyToggle.state = settings.ntfyEnabled ? .on : .off
        ntfyToggle.target = self
        ntfyToggle.action = #selector(toggleNtfyEnabled)
        ntfyToggle.translatesAutoresizingMaskIntoConstraints = false
        ntfyToggle.widthAnchor.constraint(equalToConstant: 18).isActive = true
        ntfyToggle.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let toggleRow = makeRow(
            icon: "iphone.radiowaves.left.and.right",
            title: "推送到手机",
            detail: settings.ntfyEnabled ? "提醒触发时，同时推送到手机" : "关闭时不会发送任何网络请求",
            control: ntfyToggle
        )
        appendSectionContent(toggleRow, to: card)

        if settings.ntfyEnabled {
            appendSectionContent(makeNtfyPairingPanel(), to: card)
            appendSectionContent(makeNtfyMessagePanel(), to: card)
            appendSectionContent(makeNtfyAdvancedPanel(), to: card)
        }

        return card
    }

    private func makeNtfyPairingPanel() -> NSView {
        let panel = makeNtfyPanel()

        let qrView = NSImageView()
        qrView.translatesAutoresizingMaskIntoConstraints = false
        qrView.imageScaling = .scaleProportionallyUpOrDown
        qrView.wantsLayer = true
        qrView.layer?.backgroundColor = NSColor.white.cgColor
        qrView.layer?.cornerRadius = 8
        qrView.image = makeQRImage(
            from: NtfyPusher.qrPayload(server: settings.ntfyServer, topic: settings.ntfyTopic),
            size: 132
        )
        panel.addSubview(qrView)

        let steps = label(
            "① 手机安装 ntfy App（App Store / Google Play）\n② 用手机扫描左侧二维码，订阅你的频道\n③ 完成，提醒会同时推到手机",
            size: 12, weight: .regular, color: .labelColor
        )
        steps.maximumNumberOfLines = 0
        steps.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(steps)

        let channelTitle = label("你的专属频道", size: 11, weight: .medium, color: .secondaryLabelColor)
        channelTitle.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(channelTitle)

        ntfyTopicField.stringValue = settings.ntfyTopic
        ntfyTopicField.isEditable = true
        ntfyTopicField.isSelectable = true
        ntfyTopicField.isBordered = true
        ntfyTopicField.bezelStyle = .roundedBezel
        ntfyTopicField.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        ntfyTopicField.placeholderString = NtfyPusher.topicPrefix + "..."
        ntfyTopicField.target = self
        ntfyTopicField.action = #selector(commitNtfyTopic)
        ntfyTopicField.cell?.sendsActionOnEndEditing = true
        ntfyTopicField.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(ntfyTopicField)

        let buttonStack = NSStackView()
        buttonStack.orientation = .horizontal
        buttonStack.spacing = 6
        buttonStack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(buttonStack)

        let randomButton = NSButton(title: "随机", target: self, action: #selector(regenerateNtfyTopic))
        randomButton.bezelStyle = .rounded
        randomButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        buttonStack.addArrangedSubview(randomButton)

        let copyButton = NSButton(title: "复制", target: self, action: #selector(copyNtfyTopic))
        copyButton.bezelStyle = .rounded
        copyButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        buttonStack.addArrangedSubview(copyButton)

        let hint = label("可直接编辑频道名，或点「随机」生成。改完手机需订阅同名频道（建议扫码免手抄）。", size: 11, weight: .regular, color: .secondaryLabelColor)
        hint.maximumNumberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(hint)

        let downloadLink = NSButton(title: "没有 App？获取 ntfy 客户端", target: self, action: #selector(openNtfyDownloadPage))
        downloadLink.isBordered = false
        downloadLink.bezelStyle = .inline
        downloadLink.contentTintColor = .linkColor
        downloadLink.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        downloadLink.setButtonType(.momentaryChange)
        downloadLink.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(downloadLink)

        let testButton = NSButton(title: "发送测试推送", target: self, action: #selector(sendNtfyTest))
        testButton.bezelStyle = .rounded
        testButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        testButton.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(testButton)

        NSLayoutConstraint.activate([
            qrView.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            qrView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            qrView.widthAnchor.constraint(equalToConstant: 132),
            qrView.heightAnchor.constraint(equalToConstant: 132),

            testButton.topAnchor.constraint(equalTo: qrView.bottomAnchor, constant: 12),
            testButton.centerXAnchor.constraint(equalTo: qrView.centerXAnchor),
            testButton.bottomAnchor.constraint(lessThanOrEqualTo: panel.bottomAnchor, constant: -16),

            steps.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            steps.leadingAnchor.constraint(equalTo: qrView.trailingAnchor, constant: 18),
            steps.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            channelTitle.topAnchor.constraint(equalTo: steps.bottomAnchor, constant: 12),
            channelTitle.leadingAnchor.constraint(equalTo: steps.leadingAnchor),

            ntfyTopicField.topAnchor.constraint(equalTo: channelTitle.bottomAnchor, constant: 4),
            ntfyTopicField.leadingAnchor.constraint(equalTo: steps.leadingAnchor),
            ntfyTopicField.heightAnchor.constraint(equalToConstant: 24),

            buttonStack.centerYAnchor.constraint(equalTo: ntfyTopicField.centerYAnchor),
            buttonStack.leadingAnchor.constraint(equalTo: ntfyTopicField.trailingAnchor, constant: 8),
            buttonStack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            hint.topAnchor.constraint(equalTo: ntfyTopicField.bottomAnchor, constant: 8),
            hint.leadingAnchor.constraint(equalTo: steps.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            downloadLink.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 6),
            downloadLink.leadingAnchor.constraint(equalTo: steps.leadingAnchor),
            downloadLink.trailingAnchor.constraint(lessThanOrEqualTo: panel.trailingAnchor, constant: -16),
            downloadLink.bottomAnchor.constraint(lessThanOrEqualTo: panel.bottomAnchor, constant: -16)
        ])

        return panel
    }

    private func makeNtfyMessagePanel() -> NSView {
        let panel = makeNtfyPanel()

        let title = label("推送内容", size: 12, weight: .semibold, color: .labelColor)
        title.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(title)

        ntfyMessageField.stringValue = settings.ntfyMessage
        ntfyMessageField.placeholderString = "起来走走吧！🚶"
        ntfyMessageField.isBordered = true
        ntfyMessageField.bezelStyle = .roundedBezel
        ntfyMessageField.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        ntfyMessageField.target = self
        ntfyMessageField.action = #selector(commitNtfyMessage)
        ntfyMessageField.cell?.sendsActionOnEndEditing = true
        ntfyMessageField.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(ntfyMessageField)

        let hint = label("可用 %d 插入已坐分钟数，例如「久坐 %d 分钟，起来走两步」。", size: 11, weight: .regular, color: .secondaryLabelColor)
        hint.maximumNumberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(hint)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: panel.topAnchor, constant: 14),
            title.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            ntfyMessageField.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6),
            ntfyMessageField.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            ntfyMessageField.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            ntfyMessageField.heightAnchor.constraint(equalToConstant: 26),

            hint.topAnchor.constraint(equalTo: ntfyMessageField.bottomAnchor, constant: 6),
            hint.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            hint.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            hint.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -14)
        ])

        return panel
    }

    private func makeNtfyAdvancedPanel() -> NSView {
        let panel = makeNtfyPanel()

        let disclosure = NSButton(
            title: ntfyAdvancedExpanded ? "▾ 高级设置" : "▸ 高级设置",
            target: self,
            action: #selector(toggleNtfyAdvanced)
        )
        disclosure.isBordered = false
        disclosure.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        disclosure.contentTintColor = .secondaryLabelColor
        disclosure.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(disclosure)

        var constraints: [NSLayoutConstraint] = [
            disclosure.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            disclosure.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14)
        ]

        if ntfyAdvancedExpanded {
            let serverTitle = label("服务器地址", size: 11, weight: .medium, color: .secondaryLabelColor)
            serverTitle.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(serverTitle)

            ntfyServerField.stringValue = settings.ntfyServer
            ntfyServerField.placeholderString = NtfyPusher.defaultServer
            ntfyServerField.isBordered = true
            ntfyServerField.bezelStyle = .roundedBezel
            ntfyServerField.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
            ntfyServerField.target = self
            ntfyServerField.action = #selector(commitNtfyServer)
            ntfyServerField.cell?.sendsActionOnEndEditing = true
            ntfyServerField.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(ntfyServerField)

            let serverHint = label("默认 ntfy.sh；自托管可改（建议使用 https 地址）。", size: 11, weight: .regular, color: .secondaryLabelColor)
            serverHint.maximumNumberOfLines = 0
            serverHint.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(serverHint)

            let priorityTitle = label("优先级", size: 11, weight: .medium, color: .secondaryLabelColor)
            priorityTitle.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(priorityTitle)

            ntfyPriorityPopup.removeAllItems()
            ntfyPriorityPopup.addItems(withTitles: ["1 最低", "2 较低", "3 默认", "4 较高", "5 最高"])
            ntfyPriorityPopup.selectItem(at: min(max(settings.ntfyPriority - 1, 0), 4))
            ntfyPriorityPopup.target = self
            ntfyPriorityPopup.action = #selector(changeNtfyPriority)
            ntfyPriorityPopup.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(ntfyPriorityPopup)

            constraints.append(contentsOf: [
                serverTitle.topAnchor.constraint(equalTo: disclosure.bottomAnchor, constant: 10),
                serverTitle.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),

                ntfyServerField.topAnchor.constraint(equalTo: serverTitle.bottomAnchor, constant: 4),
                ntfyServerField.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
                ntfyServerField.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
                ntfyServerField.heightAnchor.constraint(equalToConstant: 24),

                serverHint.topAnchor.constraint(equalTo: ntfyServerField.bottomAnchor, constant: 4),
                serverHint.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
                serverHint.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

                priorityTitle.topAnchor.constraint(equalTo: serverHint.bottomAnchor, constant: 10),
                priorityTitle.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),

                ntfyPriorityPopup.topAnchor.constraint(equalTo: priorityTitle.bottomAnchor, constant: 4),
                ntfyPriorityPopup.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
                ntfyPriorityPopup.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -14)
            ])
        } else {
            constraints.append(disclosure.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12))
        }

        NSLayoutConstraint.activate(constraints)
        return panel
    }

    private func makeNtfyPanel() -> NSView {
        let panel = NSView()
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.wantsLayer = true
        panel.layer?.backgroundColor = UITheme.panelFill.cgColor
        panel.layer?.cornerRadius = 16
        panel.layer?.borderWidth = 1
        panel.layer?.borderColor = UITheme.panelBorder.cgColor
        return panel
    }

    private func makeQRImage(from string: String, size: CGFloat) -> NSImage? {
        guard let data = string.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage, output.extent.width > 0 else { return nil }
        let scale = size / output.extent.width
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: scaled)
        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(rep)
        return image
    }

    @objc private func toggleNtfyEnabled() {
        settings.ntfyEnabled = (ntfyToggle.state == .on)
        if settings.ntfyEnabled {
            _ = settings.ntfyTopic // 触发懒生成，保证频道已就绪
        }
        onSettingsChanged?()
        rebuildContent(preserveScroll: true)
    }

    @objc private func copyNtfyTopic() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(settings.ntfyTopic, forType: .string)
    }

    @objc private func openNtfyDownloadPage() {
        // 统一指向 ntfy 官方手机订阅页，由官方维护各商店下载入口，避免硬编码商店链接失效
        if let url = URL(string: "https://ntfy.sh/docs/subscribe/phone/") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func commitNtfyTopic() {
        let sanitized = NtfyPusher.sanitizeTopic(ntfyTopicField.stringValue)
        // 留空或全为非法字符时回退到随机生成，避免推到空 topic
        settings.ntfyTopic = sanitized.isEmpty ? NtfyPusher.generateTopic() : sanitized
        onSettingsChanged?()
        rebuildContent(preserveScroll: true) // 刷新二维码与字段显示
    }

    @objc private func regenerateNtfyTopic() {
        settings.ntfyTopic = NtfyPusher.generateTopic()
        onSettingsChanged?()
        rebuildContent(preserveScroll: true)
    }

    @objc private func commitNtfyMessage() {
        let value = ntfyMessageField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.ntfyMessage = value.isEmpty ? "起来走走吧！🚶" : ntfyMessageField.stringValue
    }

    @objc private func commitNtfyServer() {
        let value = ntfyServerField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.ntfyServer = value.isEmpty ? NtfyPusher.defaultServer : value
        rebuildContent(preserveScroll: true) // 服务器变化后刷新二维码
    }

    @objc private func changeNtfyPriority() {
        settings.ntfyPriority = ntfyPriorityPopup.indexOfSelectedItem + 1
    }

    @objc private func toggleNtfyAdvanced() {
        ntfyAdvancedExpanded.toggle()
        rebuildContent(preserveScroll: true)
    }

    @objc private func sendNtfyTest() {
        let server = settings.ntfyServer
        let topic = settings.ntfyTopic
        let priority = settings.ntfyPriority
        let body = String(format: settings.ntfyMessage, settings.workDurationMinutes)
        let pusher = ntfyPusher
        Task { @MainActor in
            do {
                try await pusher.push(
                    server: server, topic: topic,
                    title: "DingdingWalk", body: body, priority: priority
                )
                self.presentNtfyTestResult(success: true, message: nil)
            } catch {
                self.presentNtfyTestResult(success: false, message: error.localizedDescription)
            }
        }
    }

    private func presentNtfyTestResult(success: Bool, message: String?) {
        let alert = NSAlert()
        if success {
            alert.messageText = "已发送，请查看手机 ✅"
            alert.informativeText = "如果没收到，请确认手机 ntfy App 已订阅你的频道。"
        } else {
            alert.alertStyle = .warning
            alert.messageText = "发送失败"
            alert.informativeText = message ?? "请检查网络或服务器地址后重试。"
        }
        alert.addButton(withTitle: "好")
        if let window = self.window {
            alert.beginSheetModal(for: window, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }

    private func addContentView(_ view: NSView) {
        contentStack.addArrangedSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }

    private func appendSectionContent(_ view: NSView, to card: NSStackView) {
        card.addArrangedSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalTo: card.widthAnchor, constant: -(card.edgeInsets.left + card.edgeInsets.right)).isActive = true
    }

    private func makeSectionCard(title: String, description: String? = nil) -> NSStackView {
        let card = NSStackView()
        card.orientation = .vertical
        card.alignment = .width
        card.spacing = 12
        card.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        card.translatesAutoresizingMaskIntoConstraints = false
        card.wantsLayer = true
        card.layer?.backgroundColor = UITheme.panelFillStrong.cgColor
        card.layer?.cornerRadius = 22
        card.layer?.borderWidth = 1
        card.layer?.borderColor = UITheme.panelBorder.cgColor

        let titleLabel = label(title, size: 16, weight: .semibold, color: .labelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addArrangedSubview(titleLabel)
        titleLabel.widthAnchor.constraint(equalTo: card.widthAnchor, constant: -(card.edgeInsets.left + card.edgeInsets.right)).isActive = true

        if let description, !description.isEmpty {
            let descriptionLabel = label(description, size: 12, weight: .regular, color: .secondaryLabelColor)
            descriptionLabel.maximumNumberOfLines = 0
            descriptionLabel.lineBreakMode = .byWordWrapping
            descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
            card.addArrangedSubview(descriptionLabel)
            descriptionLabel.widthAnchor.constraint(equalTo: card.widthAnchor, constant: -(card.edgeInsets.left + card.edgeInsets.right)).isActive = true
        }

        return card
    }

    private func makeRow(icon: String, title: String, detail: String? = nil, control: NSView) -> NSView {
        makeSettingsRow(icon: icon, title: title, detail: detail, control: control, textAlignment: .left)
    }

    private func makeSettingsRow(
        icon: String,
        title: String,
        detail: String? = nil,
        control: NSView?,
        textAlignment: NSTextAlignment
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.wantsLayer = true
        row.layer?.backgroundColor = UITheme.panelFill.cgColor
        row.layer?.cornerRadius = 16
        row.layer?.borderWidth = 1
        row.layer?.borderColor = UITheme.panelBorder.cgColor

        let iconView = makeIconView(icon)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        row.addSubview(iconView)

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .width
        textStack.spacing = 4
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentHuggingPriority(.required, for: .vertical)
        textStack.setContentCompressionResistancePriority(.required, for: .vertical)
        row.addSubview(textStack)

        let titleLabel = label(title, size: 13, weight: .semibold, color: .labelColor)
        titleLabel.alignment = textAlignment
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.addArrangedSubview(titleLabel)
        titleLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true

        if let detail, !detail.isEmpty {
            let detailLabel = label(detail, size: 12, weight: .regular, color: .secondaryLabelColor)
            detailLabel.alignment = textAlignment
            detailLabel.maximumNumberOfLines = 3
            detailLabel.translatesAutoresizingMaskIntoConstraints = false
            textStack.addArrangedSubview(detailLabel)
            detailLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true
        }

        var constraints: [NSLayoutConstraint] = [
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 76),

            iconView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 18),
            iconView.topAnchor.constraint(equalTo: titleLabel.topAnchor, constant: 1),

            textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            textStack.topAnchor.constraint(greaterThanOrEqualTo: row.topAnchor, constant: 14),
            textStack.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -14)
        ]

        if let control {
            control.setContentHuggingPriority(.required, for: .horizontal)
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addSubview(control)
            constraints.append(contentsOf: [
                textStack.trailingAnchor.constraint(equalTo: control.leadingAnchor, constant: -16),
                control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
                control.centerYAnchor.constraint(equalTo: textStack.centerYAnchor)
            ])
        } else {
            constraints.append(textStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16))
        }

        NSLayoutConstraint.activate(constraints)

        return row
    }

    private func makeActionRow(icon: String, title: String, button: NSButton, detail: String? = nil) -> NSView {
        button.bezelStyle = .rounded
        button.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        button.setButtonType(.momentaryPushIn)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
        return makeRow(icon: icon, title: title, detail: detail, control: button)
    }

    private func makeEmptyRuleRow(icon: String, title: String, detail: String) -> NSView {
        makeSettingsRow(icon: icon, title: title, detail: detail, control: nil, textAlignment: .left)
    }

    private func makeStatsMetricCard(title: String, unit: String, color: NSColor) -> (NSView, NSTextField) {
        let panel = makeStatsPanel(cornerRadius: 16)

        let titleLabel = label(title, size: 11, weight: .medium, color: .secondaryLabelColor)
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(titleLabel)

        let valueLabel = NSTextField(labelWithString: "0")
        valueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .bold)
        valueLabel.textColor = color
        valueLabel.alignment = .right
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(valueLabel)

        let unitLabel = label(unit, size: 12, weight: .medium, color: .secondaryLabelColor)
        unitLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(unitLabel)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),

            valueLabel.centerXAnchor.constraint(equalTo: panel.centerXAnchor, constant: -10),
            valueLabel.centerYAnchor.constraint(equalTo: panel.centerYAnchor, constant: 10),
            unitLabel.leadingAnchor.constraint(equalTo: valueLabel.trailingAnchor, constant: 3),
            unitLabel.lastBaselineAnchor.constraint(equalTo: valueLabel.lastBaselineAnchor, constant: -4)
        ])

        return (panel, valueLabel)
    }

    private func makeStatsResponsePanel() -> NSView {
        let panel = makeStatsPanel(cornerRadius: 16)

        let titleLabel = label("今日响应率", size: 12, weight: .medium, color: .secondaryLabelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(titleLabel)

        let valueLabel = label("-%", size: 24, weight: .bold, color: .labelColor)
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(valueLabel)
        embeddedStatsResponseLabel = valueLabel

        let bar = NSProgressIndicator()
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 100
        bar.doubleValue = 0
        bar.controlTint = .blueControlTint
        bar.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(bar)
        embeddedStatsResponseBar = bar

        let descLabel = label("今日暂无提醒记录", size: 11, weight: .regular, color: .tertiaryLabelColor)
        descLabel.lineBreakMode = .byTruncatingTail
        descLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(descLabel)
        embeddedStatsResponseDescLabel = descLabel

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14),

            valueLabel.centerYAnchor.constraint(equalTo: panel.centerYAnchor, constant: 8),
            valueLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14),

            bar.centerYAnchor.constraint(equalTo: valueLabel.centerYAnchor),
            bar.leadingAnchor.constraint(equalTo: valueLabel.trailingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: descLabel.leadingAnchor, constant: -10),

            descLabel.centerYAnchor.constraint(equalTo: valueLabel.centerYAnchor),
            descLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -14),
            descLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 170)
        ])

        return panel
    }

    private func makeStatsChartPanel() -> NSView {
        let panel = makeStatsPanel(cornerRadius: 16)

        let titleLabel = label("最近 7 天活动节奏", size: 13, weight: .semibold, color: .labelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(titleLabel)

        let subtitleLabel = label("更高的柱子表示当天完成了更多次起身活动。", size: 11, weight: .regular, color: .tertiaryLabelColor)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(subtitleLabel)

        let chartView = BarChartView()
        chartView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(chartView)
        embeddedStatsChartView = chartView

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            chartView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 10),
            chartView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            chartView.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            chartView.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12)
        ])

        return panel
    }

    private func makeStatsPanel(cornerRadius: CGFloat) -> NSView {
        let panel = NSView()
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.wantsLayer = true
        panel.layer?.backgroundColor = UITheme.panelFill.cgColor
        panel.layer?.cornerRadius = cornerRadius
        panel.layer?.borderWidth = 1
        panel.layer?.borderColor = UITheme.panelBorder.cgColor
        return panel
    }

    private func refreshEmbeddedStats() {
        let stats = StatsManager.shared
        let recentDays = stats.recentDays(7)
        let totalMinutes = stats.todayStandDurationMinutes()
        let reminders = stats.todayReminders()
        let stands = stats.todayCount()
        let signature = [
            "\(stands)",
            "\(stats.currentStreak())",
            "\(totalMinutes)",
            "\(reminders)",
            recentDays.map { "\($0.date):\($0.count)" }.joined(separator: ",")
        ].joined(separator: "|")

        guard signature != lastEmbeddedStatsSignature else { return }
        lastEmbeddedStatsSignature = signature

        embeddedStatsTodayLabel?.stringValue = "\(stats.todayCount())"
        embeddedStatsStreakLabel?.stringValue = "\(stats.currentStreak())"

        embeddedStatsTotalLabel?.stringValue = "\(totalMinutes)"

        if reminders > 0 {
            let pct = Int(stats.todayCompletionRate() * 100)
            embeddedStatsResponseLabel?.stringValue = "\(pct)%"
            embeddedStatsResponseBar?.doubleValue = Double(pct)
            embeddedStatsResponseDescLabel?.stringValue = "提醒 \(reminders) 次，完成 \(stands) 次"
        } else {
            embeddedStatsResponseLabel?.stringValue = "-%"
            embeddedStatsResponseBar?.doubleValue = 0
            embeddedStatsResponseDescLabel?.stringValue = "今日暂无提醒记录"
        }

        embeddedStatsChartView?.data = recentDays
    }

    private func buildWorkdayRulesCard() -> NSStackView {
        let card = makeSectionCard(title: "法定工作日规则", description: "根据中国法定工作日与调休安排决定今天是否自动提醒。")

        let toggleRow = makeRow(
            icon: "calendar.badge.clock",
            title: "启用工作日限制",
            detail: "仅在法定工作日和调休工作日自动提醒",
            control: workdayToggle
        )
        appendSectionContent(toggleRow, to: card)

        let refreshButton = NSButton(title: "刷新", target: self, action: #selector(refreshHolidayData))
        refreshButton.bezelStyle = .rounded
        refreshButton.font = NSFont.systemFont(ofSize: 13, weight: .semibold)

        let refreshControl = NSStackView()
        refreshControl.orientation = .vertical
        refreshControl.alignment = .trailing
        refreshControl.spacing = 8
        refreshControl.translatesAutoresizingMaskIntoConstraints = false
        refreshControl.addArrangedSubview(refreshButton)
        refreshControl.addArrangedSubview(holidayStatusLabel)

        let refreshRow = makeRow(
            icon: "arrow.clockwise",
            title: "节假日数据",
            detail: "更新远程节假日与调休安排",
            control: refreshControl
        )
        appendSectionContent(refreshRow, to: card)

        if isNonWorkdayState(currentWorkScheduleState()) {
            appendSectionContent(makeNonWorkdayBanner(), to: card)
        }

        return card
    }

    private func buildWorkdayAndTimeCard() -> NSStackView {
        let card = makeSectionCard(title: "工作日与时间", description: "参考 HealthTick 的轻量设置方式，集中配置上班日、工作时间和免提醒时段。")
        appendManualWorkdaysContent(to: card)
        appendDefaultWorkHoursContent(to: card)
        appendInlineQuietRulesContent(to: card)
        return card
    }

    private func appendDefaultWorkHoursContent(to card: NSStackView) {
        let configuration = settings.workScheduleConfiguration

        let timeControl = NSStackView()
        timeControl.orientation = .horizontal
        timeControl.alignment = .centerY
        timeControl.spacing = 8
        timeControl.translatesAutoresizingMaskIntoConstraints = false
        timeControl.addArrangedSubview(defaultWorkStartPicker)
        timeControl.addArrangedSubview(label("-", size: 13, weight: .medium, color: .secondaryLabelColor))
        timeControl.addArrangedSubview(defaultWorkEndPicker)

        let timeStack = NSStackView()
        timeStack.orientation = .vertical
        timeStack.alignment = .trailing
        timeStack.spacing = 8
        timeStack.translatesAutoresizingMaskIntoConstraints = false
        timeStack.addArrangedSubview(workHoursToggle)
        timeStack.addArrangedSubview(timeControl)

        let detail = configuration.workHoursEnabled
            ? "只在该时段内触发久坐提醒"
            : "已关闭具体时间限制，工作日全天可提醒"
        let row = makeRow(
            icon: "clock.fill",
            title: "工作时间",
            detail: detail,
            control: timeStack
        )
        appendSectionContent(row, to: card)
    }

    private func appendManualWorkdaysContent(to card: NSStackView) {
        let configuration = settings.workScheduleConfiguration
        let legalModeEnabled = configuration.workdayModeEnabled

        let weekdayStack = NSStackView()
        weekdayStack.orientation = .horizontal
        weekdayStack.alignment = .centerY
        weekdayStack.spacing = 6
        weekdayStack.translatesAutoresizingMaskIntoConstraints = false

        for weekday in displayWeekdays() {
            let isSelected = configuration.manualWorkdays.contains(weekday)
            let button = NSButton(title: shortWeekdayTitle(weekday), target: self, action: #selector(toggleManualWeekday(_:)))
            button.tag = weekday.rawValue
            button.setButtonType(.toggle)
            button.state = isSelected ? .on : .off
            configurePillButton(button, selected: isSelected, enabled: !legalModeEnabled)
            weekdayStack.addArrangedSubview(button)
        }

        let weekdayDetail = legalModeEnabled
            ? "已启用法定工作日规则"
            : "可多选，修改后休息制度显示为自定义"
        appendSectionContent(
            makeRow(icon: "calendar", title: "星期", detail: weekdayDetail, control: weekdayStack),
            to: card
        )

        let patternStack = NSStackView()
        patternStack.orientation = .vertical
        patternStack.alignment = .trailing
        patternStack.spacing = 8
        patternStack.translatesAutoresizingMaskIntoConstraints = false

        let patternControl = NSSegmentedControl(
            labels: ["双休", "单休", "大小周"],
            trackingMode: .selectOne,
            target: self,
            action: #selector(changeWorkPattern(_:))
        )
        patternControl.segmentStyle = .rounded
        patternControl.selectedSegment = selectedSegment(for: configuration.workPattern)
        patternControl.isEnabled = !legalModeEnabled
        patternControl.alphaValue = legalModeEnabled ? 0.5 : 1.0
        patternControl.translatesAutoresizingMaskIntoConstraints = false
        patternControl.widthAnchor.constraint(equalToConstant: 220).isActive = true
        patternStack.addArrangedSubview(patternControl)

        if case .bigSmallWeek(let currentWeekIsBig) = configuration.workPattern {
            let bigSmallControl = NSSegmentedControl(
                labels: ["本周是大周", "本周是小周"],
                trackingMode: .selectOne,
                target: self,
                action: #selector(changeBigSmallWeek(_:))
            )
            bigSmallControl.segmentStyle = .rounded
            bigSmallControl.selectedSegment = currentWeekIsBig ? 0 : 1
            bigSmallControl.isEnabled = !legalModeEnabled
            bigSmallControl.alphaValue = legalModeEnabled ? 0.5 : 1.0
            bigSmallControl.translatesAutoresizingMaskIntoConstraints = false
            bigSmallControl.widthAnchor.constraint(equalToConstant: 220).isActive = true
            patternStack.addArrangedSubview(bigSmallControl)
        }

        let patternDetail = legalModeEnabled
            ? "已启用法定工作日规则"
            : workPatternDetail(configuration.workPattern)
        appendSectionContent(
            makeRow(icon: "calendar.badge.plus", title: "休息制度", detail: patternDetail, control: patternStack),
            to: card
        )

        if legalModeEnabled {
            appendSectionContent(makeLegalWorkdayNotice(), to: card)
        }
    }

    private func appendInlineQuietRulesContent(to card: NSStackView) {
        let configuration = settings.workScheduleConfiguration
        let header = makeInlineHeaderRow(
            icon: "moon.zzz",
            title: "免提醒时段",
            detail: "午休、会议或培训期间暂停提醒，结束后重新开始一轮",
            actionTitle: "新增",
            action: #selector(addRepeatQuietRule)
        )
        appendSectionContent(header, to: card)

        if configuration.repeatQuietRules.isEmpty {
            appendSectionContent(
                makeEmptyRuleRow(
                    icon: "tray",
                    title: "暂无免提醒时段",
                    detail: "可新增午休、会议等固定免提醒时间"
                ),
                to: card
            )
            return
        }

        for (index, rule) in configuration.repeatQuietRules.enumerated() {
            appendSectionContent(makeInlineQuietRuleRow(rule: rule, index: index), to: card)
            if expandedQuietRuleID == rule.id {
                appendSectionContent(makeQuietWeekdayPickerRow(rule: rule, index: index), to: card)
            }
        }
    }

    private func makeInlineHeaderRow(icon: String, title: String, detail: String, actionTitle: String, action: Selector) -> NSView {
        let button = NSButton(title: actionTitle, target: self, action: action)
        return makeActionRow(icon: icon, title: title, button: button, detail: detail)
    }

    private func makeInlineQuietRuleRow(rule: RepeatingScheduleRule, index: Int) -> NSView {
        let startPicker = inlineTimePicker(for: rule.range.start) { [weak self] time in
            self?.changeQuietRuleStart(index: index, time: time)
        }
        let endPicker = inlineTimePicker(for: rule.range.end) { [weak self] time in
            self?.changeQuietRuleEnd(index: index, time: time)
        }
        let weekdayButton = NSButton(title: quietWeekdaySummary(rule), target: self, action: #selector(toggleQuietWeekdayExpansion(_:)))
        weekdayButton.bezelStyle = .rounded
        weekdayButton.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        weekdayButton.tag = index
        weekdayButton.translatesAutoresizingMaskIntoConstraints = false

        let deleteButton = NSButton(title: "", target: self, action: #selector(deleteRepeatQuietRule(_:)))
        deleteButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)
        deleteButton.imagePosition = .imageOnly
        deleteButton.bezelStyle = .circular
        deleteButton.tag = index
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.widthAnchor.constraint(equalToConstant: 26).isActive = true
        deleteButton.heightAnchor.constraint(equalToConstant: 26).isActive = true

        let control = NSStackView()
        control.orientation = .horizontal
        control.alignment = .centerY
        control.spacing = 8
        control.translatesAutoresizingMaskIntoConstraints = false
        control.addArrangedSubview(startPicker)
        control.addArrangedSubview(label("-", size: 13, weight: .medium, color: .secondaryLabelColor))
        control.addArrangedSubview(endPicker)
        control.addArrangedSubview(weekdayButton)
        control.addArrangedSubview(deleteButton)

        return makeRow(
            icon: "moon.fill",
            title: formatted(rule.range),
            detail: quietRuleDetail(rule),
            control: control
        )
    }

    private func makeQuietWeekdayPickerRow(rule: RepeatingScheduleRule, index: Int) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        for weekday in displayWeekdays() {
            let isSelected = quietRuleWeekdays(rule).contains(weekday)
            let button = NSButton(title: shortWeekdayTitle(weekday), target: self, action: #selector(changeQuietRuleWeekday(_:)))
            button.tag = (index * 10) + weekday.rawValue
            button.setButtonType(.toggle)
            button.state = isSelected ? .on : .off
            configurePillButton(button, selected: isSelected, enabled: true)
            stack.addArrangedSubview(button)
        }

        let everyDayButton = NSButton(title: "每天", target: self, action: #selector(clearQuietRuleWeekday(_:)))
        everyDayButton.tag = index
        everyDayButton.bezelStyle = .rounded
        everyDayButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        everyDayButton.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(everyDayButton)

        return makeRow(
            icon: "calendar",
            title: "适用星期",
            detail: "可多选；不选时表示每天生效",
            control: stack
        )
    }

    private func inlineTimePicker(for time: TimeOfDay, onChange: @escaping (TimeOfDay) -> Void) -> TimePopoverButton {
        let picker = TimePopoverButton(time: time)
        picker.onTimeChanged = onChange
        return picker
    }

    private func buildSpecialDateOverridesCard() -> NSStackView {
        let card = makeSectionCard(title: "特殊日期覆盖", description: "覆盖某一天的提醒模式，可设置当天不提醒或单独时间段。")
        let overrides = settings.workScheduleConfiguration.dateOverrides

        if overrides.isEmpty {
            appendSectionContent(
                makeEmptyRuleRow(
                    icon: "tray",
                    title: "暂无特殊日期覆盖",
                    detail: "可以新增某一天的特殊提醒安排"
                ),
                to: card
            )
        } else {
            for (index, item) in overrides.enumerated() {
                let row = makeRow(
                    icon: "calendar",
                    title: summary(for: item),
                    detail: "可编辑当天是否提醒，以及单独工作 / 免提醒时间段",
                    control: makeListActionControls(
                        index: index,
                        editSelector: #selector(editSpecialDateOverride(_:)),
                        deleteSelector: #selector(deleteSpecialDateOverride(_:))
                    )
                )
                appendSectionContent(row, to: card)
            }
        }

        let addButton = NSButton(title: "新增", target: self, action: #selector(addSpecialDateOverride))
        let addRow = makeActionRow(
            icon: "plus.circle",
            title: "新增",
            button: addButton,
            detail: "添加某一天的特殊提醒安排"
        )
        appendSectionContent(addRow, to: card)
        return card
    }

    private func makeListActionControls(index: Int, editSelector: Selector, deleteSelector: Selector) -> NSView {
        let editButton = NSButton(title: "编辑", target: self, action: editSelector)
        editButton.bezelStyle = .rounded
        editButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        editButton.tag = index
        editButton.widthAnchor.constraint(equalToConstant: 56).isActive = true

        let deleteButton = NSButton(title: "删除", target: self, action: deleteSelector)
        deleteButton.bezelStyle = .rounded
        deleteButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        deleteButton.tag = index
        deleteButton.widthAnchor.constraint(equalToConstant: 56).isActive = true

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        stack.setContentHuggingPriority(.required, for: .horizontal)
        stack.addArrangedSubview(editButton)
        stack.addArrangedSubview(deleteButton)
        return stack
    }

    private func makeNonWorkdayBanner() -> NSView {
        let banner = NSView()
        banner.translatesAutoresizingMaskIntoConstraints = false
        banner.wantsLayer = true
        banner.layer?.backgroundColor = UITheme.warning.withAlphaComponent(0.13).cgColor
        banner.layer?.cornerRadius = 16
        banner.layer?.borderWidth = 1
        banner.layer?.borderColor = UITheme.warning.withAlphaComponent(0.28).cgColor

        let iconView = makeIconView("exclamationmark.triangle.fill")
        iconView.contentTintColor = UITheme.warning
        banner.addSubview(iconView)

        let titleLabel = label("今日为非工作日，不自动提醒", size: 13, weight: .semibold, color: .labelColor)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        banner.addSubview(titleLabel)

        let detailLabel = label("如需临时启用提醒，可仅对今天开启一次。", size: 12, weight: .regular, color: .secondaryLabelColor)
        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        banner.addSubview(detailLabel)

        banner.addSubview(temporaryRunButton)

        NSLayoutConstraint.activate([
            banner.heightAnchor.constraint(greaterThanOrEqualToConstant: 82),

            iconView.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 16),
            iconView.topAnchor.constraint(equalTo: banner.topAnchor, constant: 16),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            titleLabel.topAnchor.constraint(equalTo: banner.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: temporaryRunButton.leadingAnchor, constant: -12),

            detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            detailLabel.bottomAnchor.constraint(equalTo: banner.bottomAnchor, constant: -14),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: temporaryRunButton.leadingAnchor, constant: -12),

            temporaryRunButton.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -16),
            temporaryRunButton.centerYAnchor.constraint(equalTo: banner.centerYAnchor)
        ])

        return banner
    }

    private func makeLegalWorkdayNotice() -> NSView {
        makeSettingsRow(
            icon: "checkmark.shield",
            title: "已启用法定工作日规则",
            detail: "手动星期和单双休设置暂不参与判断，法定节假日与调休工作日优先。",
            control: nil,
            textAlignment: .left
        )
    }

    private func configurePillButton(_ button: NSButton, selected: Bool, enabled: Bool) {
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        button.contentTintColor = selected ? .white : .labelColor
        button.isEnabled = enabled
        button.alphaValue = enabled ? 1.0 : 0.45
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 42).isActive = true
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        button.wantsLayer = true
        button.layer?.cornerRadius = 7
        button.layer?.backgroundColor = selected
            ? UITheme.success.cgColor
            : NSColor.quaternaryLabelColor.withAlphaComponent(0.18).cgColor
    }

    private func displayWeekdays() -> [WorkWeekday] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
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

    private func selectedSegment(for pattern: WorkPattern) -> Int {
        switch pattern {
        case .doubleWeekend:
            return 0
        case .singleWeekend:
            return 1
        case .bigSmallWeek:
            return 2
        case .custom:
            return -1
        }
    }

    private func workPatternDetail(_ pattern: WorkPattern) -> String {
        switch pattern {
        case .doubleWeekend:
            return "周一至周五工作"
        case .singleWeekend:
            return "周一至周六工作"
        case .bigSmallWeek(let currentWeekIsBig):
            return currentWeekIsBig ? "本周周六工作，下周周六休息" : "本周周六休息，下周周六工作"
        case .custom:
            return "已手动调整星期"
        }
    }

    private func retryCountOptions() -> [Int] {
        [1, 2, 3, 5, 0]
    }

    private func selectedRetryCountSegment(for count: Int) -> Int {
        retryCountOptions().firstIndex(of: count) ?? 2
    }

    private func retryCountDetail(_ count: Int) -> String {
        count == 0 ? "未完成站立前会一直提醒" : "未响应时最多重复提醒 \(count) 次"
    }

    private func makeIconView(_ symbolName: String) -> NSImageView {
        let imageView = NSImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        imageView.contentTintColor = UITheme.success
        imageView.imageScaling = .scaleProportionallyDown
        return imageView
    }

    @objc private func changeTimerRhythmPreset(_ sender: NSSegmentedControl) {
        let presets = TimerRhythmPreset.selectablePresets
        guard presets.indices.contains(sender.selectedSegment) else { return }
        let preset = presets[sender.selectedSegment]
        ensureTimerRhythmDraft()
        timerRhythmDraft?.select(preset)

        applyTimerRhythmCommit(timerRhythmDraft?.commitCurrentValues())
        rebuildContent(preserveScroll: true)
    }

    @objc private func changeWorkDurationSlider() {
        previewCustomDraftValues(workMinutes: snappedWorkMinutes(Int(workDurationSlider.doubleValue.rounded())))
        scheduleRhythmSliderCommit()
    }

    @objc private func changeBreakDurationSlider() {
        previewCustomDraftValues(breakSeconds: snappedBreakSeconds(Int(breakDurationSlider.doubleValue.rounded())))
        scheduleRhythmSliderCommit()
    }

    @objc private func changeSnoozeDurationSlider() {
        previewCustomDraftValues(snoozeMinutes: snappedSnoozeMinutes(Int(snoozeDurationSlider.doubleValue.rounded())))
        scheduleRhythmSliderCommit()
    }

    private func syncTimerRhythmPresetControl() {
        let preset = selectedTimerRhythmMode()
        let presets = TimerRhythmPreset.selectablePresets
        rhythmPresetControl.selectedSegment = presets.firstIndex(of: preset) ?? -1
    }

    private func rhythmSummaryText() -> String {
        let values = selectedTimerRhythmMode() == .custom
            ? (timerRhythmDraft?.visibleValues ?? settings.customTimerRhythmValues)
            : currentTimerValues()
        return "工作 \(values.workMinutes) 分钟 · 休息 \(TimerRhythmValues.formattedBreakDuration(values.breakSeconds)) · 稍后 \(values.snoozeMinutes) 分钟"
    }

    private func ensureTimerRhythmDraft() {
        if timerRhythmDraft == nil {
            timerRhythmDraft = TimerRhythmDraft(
                selectedMode: settings.timerRhythmMode,
                savedCustomValues: settings.customTimerRhythmValues,
                currentValues: currentTimerValues()
            )
        }
    }

    private func selectedTimerRhythmMode() -> TimerRhythmPreset {
        timerRhythmDraft?.selectedMode ?? settings.timerRhythmMode
    }

    private func currentTimerValues() -> TimerRhythmValues {
        TimerRhythmValues(
            workMinutes: settings.workDurationMinutes,
            breakSeconds: settings.breakDurationSeconds,
            snoozeMinutes: settings.snoozeDuration
        )
    }

    private func syncTimerFieldsFromDraft() {
        ensureTimerRhythmDraft()
        let values = timerRhythmDraft?.visibleValues ?? currentTimerValues()
        customDurationField.stringValue = TimerRhythmValues.formattedMinuteDuration(values.workMinutes)
        breakDurationField.stringValue = TimerRhythmValues.formattedBreakDuration(values.breakSeconds)
        snoozeDurationField.stringValue = TimerRhythmValues.formattedMinuteDuration(values.snoozeMinutes)
        workDurationSlider.doubleValue = Double(values.workMinutes)
        breakDurationSlider.doubleValue = Double(values.breakSeconds)
        snoozeDurationSlider.doubleValue = Double(values.snoozeMinutes)
    }

    private func previewCustomDraftValues(workMinutes: Int? = nil, breakSeconds: Int? = nil, snoozeMinutes: Int? = nil) {
        ensureTimerRhythmDraft()
        var values = timerRhythmDraft?.visibleValues ?? settings.customTimerRhythmValues
        if let workMinutes {
            values.workMinutes = snappedWorkMinutes(workMinutes)
        }
        if let breakSeconds {
            values.breakSeconds = snappedBreakSeconds(breakSeconds)
        }
        if let snoozeMinutes {
            values.snoozeMinutes = snappedSnoozeMinutes(snoozeMinutes)
        }
        timerRhythmDraft?.setCustomValues(values)
        syncTimerFieldsFromDraft()
    }

    private func applyCustomDraftValues(workMinutes: Int? = nil, breakSeconds: Int? = nil, snoozeMinutes: Int? = nil) {
        previewCustomDraftValues(workMinutes: workMinutes, breakSeconds: breakSeconds, snoozeMinutes: snoozeMinutes)
        applyTimerRhythmCommit(timerRhythmDraft?.commitCurrentValues())
    }

    private func scheduleRhythmSliderCommit() {
        rhythmSliderCommitTimer?.invalidate()
        rhythmSliderCommitTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            self?.commitPendingRhythmSliderChange()
        }
    }

    private func commitPendingRhythmSliderChange() {
        guard rhythmSliderCommitTimer != nil else { return }
        rhythmSliderCommitTimer?.invalidate()
        rhythmSliderCommitTimer = nil
        applyTimerRhythmCommit(timerRhythmDraft?.commitCurrentValues())
    }

    private func snappedWorkMinutes(_ value: Int) -> Int {
        TimerRhythmScale.work.snappedValue(for: value)
    }

    private func snappedBreakSeconds(_ value: Int) -> Int {
        TimerRhythmScale.breakDuration.snappedValue(for: value)
    }

    private func snappedSnoozeMinutes(_ value: Int) -> Int {
        TimerRhythmScale.snooze.snappedValue(for: value)
    }

    private func applyTimerRhythmCommit(_ commit: TimerRhythmCommit?) {
        guard let commit else { return }
        let previous = currentTimerValues()
        settings.timerRhythmMode = commit.mode
        settings.workDurationMinutes = commit.values.workMinutes
        settings.breakDurationSeconds = commit.values.breakSeconds
        settings.snoozeDuration = commit.values.snoozeMinutes
        if commit.saveAsCustom {
            settings.customTimerRhythmValues = commit.values
        }
        timerRhythmDraft = TimerRhythmDraft(
            selectedMode: commit.mode,
            savedCustomValues: settings.customTimerRhythmValues,
            currentValues: commit.values
        )
        syncTimerRhythmPresetControl()
        syncTimerFieldsFromDraft()
        onSettingsChanged?()

        if previous.workMinutes != commit.values.workMinutes {
            scheduleCountdownResetPrompt(for: .workDuration)
        } else if previous.breakSeconds != commit.values.breakSeconds {
            scheduleCountdownResetPrompt(for: .breakDuration)
        }
    }

    @objc private func toggleWorkdayMode() {
        updateScheduleConfiguration { configuration in
            configuration.workdayModeEnabled = (workdayToggle.state == .on)
        }
    }

    @objc private func toggleWorkHours() {
        updateScheduleConfiguration { configuration in
            configuration.workHoursEnabled = (workHoursToggle.state == .on)
        }
    }

    @objc private func toggleManualWeekday(_ sender: NSButton) {
        guard let weekday = WorkWeekday(rawValue: sender.tag) else { return }
        updateScheduleConfiguration { configuration in
            var workdays = configuration.manualWorkdays
            if workdays.contains(weekday) {
                workdays.remove(weekday)
            } else {
                workdays.insert(weekday)
            }
            configuration.applyManualWorkdays(workdays)
        }
    }

    @objc private func changeWorkPattern(_ sender: NSSegmentedControl) {
        updateScheduleConfiguration { configuration in
            switch sender.selectedSegment {
            case 0:
                configuration.applyWorkPattern(.doubleWeekend, referenceDate: Date(), calendar: scheduleCalendar)
            case 1:
                configuration.applyWorkPattern(.singleWeekend, referenceDate: Date(), calendar: scheduleCalendar)
            case 2:
                configuration.applyWorkPattern(.bigSmallWeek(currentWeekIsBig: true), referenceDate: Date(), calendar: scheduleCalendar)
            default:
                break
            }
        }
    }

    @objc private func changeBigSmallWeek(_ sender: NSSegmentedControl) {
        updateScheduleConfiguration { configuration in
            configuration.applyWorkPattern(
                .bigSmallWeek(currentWeekIsBig: sender.selectedSegment == 0),
                referenceDate: Date(),
                calendar: scheduleCalendar
            )
        }
    }

    @objc private func changeReminderStyle() {
        settings.reminderStyle = reminderStylePopup.indexOfSelectedItem == 0 ? .center : .topRight
        onSettingsChanged?()
    }

    @objc private func changeScreenMode() {
        settings.screenSelectionMode = screenModePopup.indexOfSelectedItem == 0 ? .followMouse : .fixedScreen
        if settings.screenSelectionMode == .fixedScreen,
           settings.fixedScreenIdentifier == nil,
           let selected = fixedScreenPopup.selectedItem?.representedObject as? String {
            settings.fixedScreenIdentifier = selected
        }
        updateFixedScreenVisibility()
        updateHint()
        onSettingsChanged?()
        if selectedTab == .reminder {
            rebuildContent(preserveScroll: true)
        }
    }

    @objc private func changeFixedScreen() {
        settings.fixedScreenIdentifier = fixedScreenPopup.selectedItem?.representedObject as? String
        onSettingsChanged?()
    }

    @objc private func changeRetryCount(_ sender: NSSegmentedControl) {
        let options = retryCountOptions()
        guard options.indices.contains(sender.selectedSegment) else { return }
        settings.maxRetryCount = options[sender.selectedSegment]
        onSettingsChanged?()
        if selectedTab == .reminder {
            rebuildContent(preserveScroll: true)
        }
    }

    @objc private func changeScreenLockBehavior(_ sender: NSSegmentedControl) {
        guard let behavior = ScreenLockBehavior(rawValue: sender.selectedSegment) else { return }
        settings.screenLockBehavior = behavior
        onSettingsChanged?()
        if selectedTab == .general {
            rebuildContent(preserveScroll: true)
        }
    }

    @objc private func enableTemporaryRunToday() {
        onTemporaryRunTodayRequested?()
        onSettingsChanged?()
        refreshLiveStatus()
    }

    @objc private func refreshHolidayData() {
        holidayStatusLabel.stringValue = "正在更新..."
        Task { [weak self] in
            guard let self else { return }
            let message = await self.onHolidayRefreshRequested?() ?? "未执行更新"
            await MainActor.run {
                self.holidayStatusLabel.stringValue = message
                self.refreshLiveStatus()
            }
        }
    }

    @objc private func openStats() {
        onStatsRequested?()
    }

    @objc private func confirmResetStats() {
        presentStatsResetConfirmation(from: window) { [weak self] in
            StatsManager.shared.resetAll()
            self?.lastEmbeddedStatsSignature = ""
            self?.refreshEmbeddedStats()
        }
    }

    @objc private func statsDidReset() {
        lastEmbeddedStatsSignature = ""
        refreshEmbeddedStats()
    }

    @objc private func openAbout() {
        onAboutRequested?()
    }

    @objc private func openOnboarding() {
        onOnboardingRequested?()
    }

    @objc private func previewReminder() {
        onReminderPreviewRequested?()
    }

    @objc private func addRepeatQuietRule() {
        updateScheduleConfiguration { configuration in
            let rule = RepeatingScheduleRule(
                id: UUID(),
                frequencyWeeks: 1,
                anchorDateKey: WorkScheduleEvaluator.anchorDateFormatter.string(from: Date()),
                weekday: nil,
                range: TimeRange(start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 13, minute: 0))
            )
            configuration.repeatQuietRules.append(rule)
            expandedQuietRuleID = rule.id
        }
    }

    @objc private func toggleQuietWeekdayExpansion(_ sender: NSButton) {
        let index = sender.tag
        let rules = settings.workScheduleConfiguration.repeatQuietRules
        guard rules.indices.contains(index) else { return }
        expandedQuietRuleID = expandedQuietRuleID == rules[index].id ? nil : rules[index].id
        rebuildContent(preserveScroll: true)
    }

    private func changeQuietRuleStart(index: Int, time: TimeOfDay) {
        updateScheduleConfiguration { configuration in
            guard configuration.repeatQuietRules.indices.contains(index) else { return }
            let existing = configuration.repeatQuietRules[index]
            let updatedRange = TimeRange(
                start: time,
                end: existing.range.end
            )
            guard updatedRange.start < updatedRange.end else { return }
            configuration.repeatQuietRules[index] = replacingRange(in: existing, with: updatedRange)
        }
    }

    private func changeQuietRuleEnd(index: Int, time: TimeOfDay) {
        updateScheduleConfiguration { configuration in
            guard configuration.repeatQuietRules.indices.contains(index) else { return }
            let existing = configuration.repeatQuietRules[index]
            let updatedRange = TimeRange(
                start: existing.range.start,
                end: time
            )
            guard updatedRange.start < updatedRange.end else { return }
            configuration.repeatQuietRules[index] = replacingRange(in: existing, with: updatedRange)
        }
    }

    @objc private func changeQuietRuleWeekday(_ sender: NSButton) {
        let index = sender.tag / 10
        let weekdayTag = sender.tag % 10
        guard let weekday = WorkWeekday(rawValue: weekdayTag) else { return }
        updateScheduleConfiguration { configuration in
            guard configuration.repeatQuietRules.indices.contains(index) else { return }
            let existing = configuration.repeatQuietRules[index]
            var weekdays = quietRuleWeekdays(existing)
            if weekdays.contains(weekday) {
                weekdays.remove(weekday)
            } else {
                weekdays.insert(weekday)
            }
            configuration.repeatQuietRules[index] = replacingWeekdays(in: existing, with: weekdays.isEmpty ? nil : weekdays)
        }
    }

    @objc private func clearQuietRuleWeekday(_ sender: NSButton) {
        let index = sender.tag
        updateScheduleConfiguration { configuration in
            guard configuration.repeatQuietRules.indices.contains(index) else { return }
            configuration.repeatQuietRules[index] = replacingWeekdays(in: configuration.repeatQuietRules[index], with: nil)
        }
    }

    @objc private func deleteRepeatQuietRule(_ sender: NSButton) {
        let index = sender.tag
        updateScheduleConfiguration { configuration in
            guard configuration.repeatQuietRules.indices.contains(index) else { return }
            if expandedQuietRuleID == configuration.repeatQuietRules[index].id {
                expandedQuietRuleID = nil
            }
            configuration.repeatQuietRules.remove(at: index)
        }
    }

    @objc private func addSpecialDateOverride() {
        presentSpecialDateOverrideEditor(title: "新增特殊日期覆盖", existingOverride: nil) { [weak self] item in
            self?.updateScheduleConfiguration { configuration in
                configuration.dateOverrides.append(item)
            }
        }
    }

    @objc private func editSpecialDateOverride(_ sender: NSButton) {
        let index = sender.tag
        let overrides = settings.workScheduleConfiguration.dateOverrides
        guard overrides.indices.contains(index) else { return }

        presentSpecialDateOverrideEditor(title: "编辑特殊日期覆盖", existingOverride: overrides[index]) { [weak self] item in
            self?.updateScheduleConfiguration { configuration in
                guard configuration.dateOverrides.indices.contains(index) else { return }
                configuration.dateOverrides[index] = item
            }
        }
    }

    @objc private func deleteSpecialDateOverride(_ sender: NSButton) {
        let index = sender.tag
        updateScheduleConfiguration { configuration in
            guard configuration.dateOverrides.indices.contains(index) else { return }
            configuration.dateOverrides.remove(at: index)
        }
    }

    private func screenIdentifier(for screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return number.stringValue
    }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, monospaced: Bool = false) -> NSTextField {
        let tf = NSTextField(wrappingLabelWithString: text)
        tf.font = monospaced
            ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        tf.textColor = color
        tf.isEditable = false
        tf.isBordered = false
        tf.backgroundColor = .clear
        return tf
    }

    private func startStatusTimer() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshLiveStatus()
        }
    }

    func refreshStatusDisplay() {
        refreshLiveStatus()
    }

    func applyHolidayOverrides(_ overrides: [Int: ChinaHolidayYearData]) {
        workdayCalendar.applyOverrides(overrides)
        refreshLiveStatus()
    }

    private func refreshLiveStatus() {
        let providerText = currentStatusProvider?() ?? ""
        let state = currentWorkScheduleState()

        if providerText.contains("已暂停") {
            statusBarLabel.stringValue = providerText
            statusBarLabel.textColor = UITheme.warning
        } else {
            statusBarLabel.stringValue = statusText(for: state)
            statusBarLabel.textColor = isNonWorkdayState(state) ? UITheme.warning : UITheme.success
        }

        let shouldShowBanner = isNonWorkdayState(state)
        if selectedTab == .workArrangement && shouldShowBanner != lastNonWorkdayBannerVisible {
            lastNonWorkdayBannerVisible = shouldShowBanner
            rebuildContent(preserveScroll: true)
        } else {
            lastNonWorkdayBannerVisible = shouldShowBanner
        }

        if selectedTab == .stats {
            refreshEmbeddedStats()
        }
    }

    private func updateDefaultWorkRange(start: TimeOfDay?, end: TimeOfDay?) {
        var configuration = settings.workScheduleConfiguration
        let updatedRange = TimeRange(
            start: start ?? configuration.defaultRange.start,
            end: end ?? configuration.defaultRange.end
        )

        guard updatedRange.start < updatedRange.end else {
            showValidationAlert(title: "无法保存工作时段", message: "下班时间必须晚于上班时间。")
            reloadFromSettings(preserveScroll: true)
            return
        }

        let previous = configuration
        configuration.defaultRange = updatedRange
        configuration.syncBiweeklySaturdayShortcutRange()
        guard configuration != previous else {
            reloadFromSettings(preserveScroll: true)
            return
        }
        settings.workScheduleConfiguration = configuration
        onSettingsChanged?()
        reloadFromSettings(preserveScroll: true)
    }

    private func updateScheduleConfiguration(_ update: (inout WorkScheduleConfiguration) -> Void) {
        var configuration = settings.workScheduleConfiguration
        let previous = configuration
        update(&configuration)
        guard configuration != previous else {
            reloadFromSettings(preserveScroll: true)
            return
        }
        settings.workScheduleConfiguration = configuration
        onSettingsChanged?()
        reloadFromSettings(preserveScroll: true)
    }

    private func presentSpecialDateOverrideEditor(
        title: String,
        existingOverride: SpecialDateOverride?,
        onSave: @escaping (SpecialDateOverride) -> Void
    ) {
        let controller = SpecialDateOverrideEditorWindowController(title: title, existingOverride: existingOverride)
        controller.onSave = onSave
        presentSheet(controller)
    }

    private func replacingRange(in rule: RepeatingScheduleRule, with range: TimeRange) -> RepeatingScheduleRule {
        RepeatingScheduleRule(
            id: rule.id,
            frequencyWeeks: rule.frequencyWeeks,
            anchorDateKey: rule.anchorDateKey,
            weekday: rule.weekday,
            range: range
        )
    }

    private func replacingWeekdays(in rule: RepeatingScheduleRule, with weekdays: Set<WorkWeekday>?) -> RepeatingScheduleRule {
        RepeatingScheduleRule(
            id: rule.id,
            frequencyWeeks: rule.frequencyWeeks,
            anchorDateKey: rule.anchorDateKey,
            weekday: nil,
            weekdays: weekdays,
            range: rule.range
        )
    }

    private func presentSheet(_ controller: NSWindowController) {
        guard activeSheetController == nil,
              let parentWindow = window,
              let sheetWindow = controller.window else {
            return
        }

        activeSheetController = controller
        parentWindow.beginSheet(sheetWindow) { [weak self] _ in
            self?.activeSheetController = nil
            self?.refreshLiveStatus()
        }
    }

    func currentWorkScheduleState(at date: Date = Date()) -> WorkScheduleState {
        let evaluator = WorkScheduleEvaluator(
            configuration: settings.workScheduleConfiguration,
            holidayCalendar: workdayCalendar
        )
        return evaluator.state(at: date, bypassWorkday: shouldBypassToday(date: date))
    }

    private func shouldBypassToday(date: Date) -> Bool {
        settings.temporaryRunDayKey == workdayCalendar.dayKey(for: date)
    }

    private func statusText(for state: WorkScheduleState, at date: Date = Date()) -> String {
        switch state {
        case .active:
            let rangeText = activeRangeText(for: date) ?? formatted(settings.workScheduleConfiguration.defaultRange)
            return "今日正常提醒，工作时段 \(rangeText)"
        case .beforeHours:
            return "当前未到上班时间"
        case .quietHours:
            return "当前处于免提醒时段"
        case .afterHours:
            return "今日工作时段已结束"
        case .nonWorkday:
            return "今日为非工作日，不自动提醒"
        }
    }

    private func activeRangeText(for date: Date) -> String? {
        effectiveWorkRanges(at: date).first(where: { $0.contains(date, calendar: scheduleCalendar) }).map(formatted(_:))
    }

    private func effectiveWorkRanges(at date: Date) -> [TimeRange] {
        let configuration = settings.workScheduleConfiguration
        let dateKey = workdayCalendar.dayKey(for: date)

        if let override = configuration.dateOverrides.first(where: { $0.dateKey == dateKey }) {
            if override.disablesAllReminders {
                return []
            }
            if let customWorkRange = override.customWorkRange {
                return [customWorkRange]
            }
        }

        if configuration.workdayModeEnabled {
            if shouldBypassToday(date: date) || workdayCalendar.shouldRunReminders(on: date, workdayModeEnabled: true) {
                return [effectiveDefaultWorkRange(for: configuration)]
            }
            return []
        }

        let weekday = WorkWeekday(rawValue: scheduleCalendar.component(.weekday, from: date)) ?? .monday
        let internalRanges = internalBigSmallWeekRanges(configuration: configuration, at: date)
        if shouldBypassToday(date: date) || configuration.manualWorkdays.contains(weekday) {
            return [effectiveDefaultWorkRange(for: configuration)] + internalRanges
        }

        return internalRanges
    }

    private func effectiveDefaultWorkRange(for configuration: WorkScheduleConfiguration) -> TimeRange {
        configuration.workHoursEnabled
            ? configuration.defaultRange
            : TimeRange(start: TimeOfDay(hour: 0, minute: 0), end: TimeOfDay(hour: 23, minute: 59))
    }

    private func internalBigSmallWeekRanges(configuration: WorkScheduleConfiguration, at date: Date) -> [TimeRange] {
        guard !configuration.workdayModeEnabled else { return [] }
        guard let rule = configuration.repeatWorkRules.first(where: { $0.id == WorkScheduleConfiguration.biweeklySaturdayShortcutRuleID }),
              rule.matches(date, calendar: scheduleCalendar, dateKeyProvider: workdayCalendar.dayKey(for:)) else {
            return []
        }
        return [configuration.workHoursEnabled ? rule.range : effectiveDefaultWorkRange(for: configuration)]
    }

    private func summary(for override: SpecialDateOverride) -> String {
        let prefix = override.displayName.map { "\(override.dateKey) · \($0)" } ?? override.dateKey
        if override.disablesAllReminders {
            return "\(prefix) · 当天不提醒"
        }
        if let workRange = override.customWorkRange, let quietRange = override.customQuietRange {
            return "\(prefix) · 工作 \(formatted(workRange)) · 免提醒 \(formatted(quietRange))"
        }
        if let workRange = override.customWorkRange {
            return "\(prefix) · 自定义工作时段 \(formatted(workRange))"
        }
        if let quietRange = override.customQuietRange {
            return "\(prefix) · 自定义免提醒时段 \(formatted(quietRange))"
        }
        return "\(prefix) · 当天不提醒"
    }

    private func weekdayTitle(_ weekday: WorkWeekday?) -> String {
        guard let weekday else { return "每天" }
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

    private func quietWeekdaySummary(_ rule: RepeatingScheduleRule) -> String {
        let weekdays = quietRuleWeekdays(rule)
        guard !weekdays.isEmpty else { return "每天" }
        return displayWeekdays()
            .filter { weekdays.contains($0) }
            .map(shortWeekdayTitle(_:))
            .joined(separator: " ")
    }

    private func quietRuleDetail(_ rule: RepeatingScheduleRule) -> String {
        "\(quietWeekdaySummary(rule))生效，命中时暂停提醒"
    }

    private func quietRuleWeekdays(_ rule: RepeatingScheduleRule) -> Set<WorkWeekday> {
        if let weekdays = rule.weekdays, !weekdays.isEmpty {
            return weekdays
        }
        if let weekday = rule.weekday {
            return [weekday]
        }
        return []
    }

    private func formatted(_ range: TimeRange) -> String {
        "\(formatted(range.start)) - \(formatted(range.end))"
    }

    private func formatted(_ time: TimeOfDay) -> String {
        String(format: "%02d:%02d", time.hour, time.minute)
    }

    private func date(for time: TimeOfDay) -> Date {
        let components = DateComponents(
            calendar: scheduleCalendar,
            timeZone: scheduleCalendar.timeZone,
            year: 2001,
            month: 1,
            day: 1,
            hour: time.hour,
            minute: time.minute
        )
        return components.date ?? Date()
    }

    private func isNonWorkdayState(_ state: WorkScheduleState) -> Bool {
        if case .nonWorkday = state {
            return true
        }
        return false
    }

    private func scheduleCountdownResetPrompt(for impact: SettingsChangeImpact) {
        guard SettingsChangePolicy.shouldPromptCountdownReset(
            for: impact,
            isSettingsWindowVisible: window?.isVisible == true
        ) else {
            return
        }

        countdownResetPromptTimer?.invalidate()
        countdownResetPromptTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.showCountdownResetPrompt()
        }
    }

    private func showCountdownResetPrompt() {
        guard !isShowingCountdownResetPrompt else { return }
        guard SettingsChangePolicy.shouldPromptCountdownReset(
            for: .workDuration,
            isSettingsWindowVisible: window?.isVisible == true
        ) else {
            return
        }

        let alert = NSAlert()
        alert.messageText = "倒计时状态已改变"
        alert.informativeText = "工作时长或休息时长已保存，是否按新设置重置当前计时？"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "重置计时")
        alert.addButton(withTitle: "稍后")

        isShowingCountdownResetPrompt = true
        if let window {
            alert.beginSheetModal(for: window) { [weak self] response in
                guard let self else { return }
                self.isShowingCountdownResetPrompt = false
                if response == .alertFirstButtonReturn {
                    self.onResetCurrentTimerRequested?()
                }
            }
        } else {
            let response = alert.runModal()
            isShowingCountdownResetPrompt = false
            if response == .alertFirstButtonReturn {
                onResetCurrentTimerRequested?()
            }
        }
    }

    private func showValidationAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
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

extension SettingsWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        commitPendingRhythmSliderChange()
        if SettingsExpansionPolicy.shouldCollapseQuietWeekdayPicker(after: .windowClosed) {
            expandedQuietRuleID = nil
        }
    }
}
