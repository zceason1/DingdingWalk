import Cocoa
import UserNotifications

// MARK: - State

typealias WalkState = BreakCyclePhase

// MARK: - AppDelegate

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate, NSMenuDelegate {

    // MARK: Managers
    let settings = SettingsManager.shared
    let stats    = StatsManager.shared
    let idle     = IdleDetector.shared
    let workdayCalendar = ChinaWorkdayCalendar()
    let holidayDataStore = ChinaHolidayDataStore()
    let ntfyPusher = NtfyPusher()

    // MARK: State Machine
    var cycle = BreakCycle()
    var appState: WalkState {
        get { cycle.phase }
        set { cycle.phase = newValue }
    }
    var activeSeconds: Int {
        get { cycle.activeSeconds }
        set { cycle.activeSeconds = newValue }
    }
    var waitingSeconds: Int {
        get { cycle.waitingSeconds }
        set { cycle.waitingSeconds = newValue }
    }
    var retryCount: Int {
        get { cycle.retryCount }
        set { cycle.retryCount = newValue }
    }
    var breakRemainingSeconds: Int {
        get { cycle.breakRemainingSeconds }
        set { cycle.breakRemainingSeconds = newValue }
    }
    var breakSkipCount: Int {
        get { cycle.breakSkipCount }
        set { cycle.breakSkipCount = newValue }
    }
    var deferredReminderPending: Bool {
        get { cycle.deferredReminderPending }
        set { cycle.deferredReminderPending = newValue }
    }
    let breakSkipRequiredClicks = 3
    var breakStartedAt: Date? = nil
    var breakUserActiveWarning = false

    var currentWorkScheduleState: WorkScheduleState?
    var lastWorkScheduleStatusKey = ""
    var bypassedWorkdayKey: String?

    // MARK: UI
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    var dashboardItem: NSMenuItem!
    let dashboardView = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 126))
    let dashboardCardView = NSView()
    let dashboardEmojiLabel = NSTextField(labelWithString: "🚶")
    let dashboardTitleLabel = NSTextField(labelWithString: "工作中")
    let dashboardDetailLabel = NSTextField(labelWithString: "")
    let dashboardCountdownLabel = NSTextField(labelWithString: "--:--")
    let dashboardTodayLabel = NSTextField(labelWithString: "今日 0 次 · 0 分钟")
    let dashboardRestButton = NSButton(title: "去休息", target: nil, action: nil)
    var pauseItem:     NSMenuItem!
    var workdayModeItem: NSMenuItem!
    var workDurationMenuItem: NSMenuItem!
    var reminderStyleMenuItem: NSMenuItem!
    var screenModeMenuItem: NSMenuItem!
    var fixedScreenMenuItem: NSMenuItem!
    var snoozeMenuItem: NSMenuItem!
    var retryMenuItem:  NSMenuItem!
    var screenLockedAt: Date?
    var screenLockPhase: WalkState?
    var lastHolidayAutoRefreshYear: Int?

    var tickTimer: Timer?
    var isPaused = false

    var welcomeWC: WelcomeWindowController?
    var statsWC:   StatsWindowController?
    var reminderWC: ReminderWindowController?
    var settingsWC: SettingsWindowController?

    // MARK: Notification IDs
    let reminderID = "walk.reminder"
    // 每次发通知时生成新 UUID，跨重启唯一，过期通知的操作直接丢弃
    var currentNotificationToken = ""

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWakeNotification),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleScreenLockedNotification),
            name: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleScreenUnlockedNotification),
            name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )

        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if !granted {
                        DispatchQueue.main.async { self.showPermissionAlert() }
                    }
                }
            case .denied:
                DispatchQueue.main.async { self.showPermissionAlert() }
            default:
                break
            }
        }

        // 清理上次会话遗留的通知，防止过期按钮被点击后无响应
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()

        registerNotificationCategories()
        loadHolidayOverrides()
        bypassedWorkdayKey = settings.temporaryRunDayKey
        buildMenu()
        setupStatusItem()
        refreshWorkSchedule(force: true)
        autoRefreshCurrentYearHolidayDataIfNeeded()
        startTicking()

        if !settings.hasLaunchedBefore {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showWelcome() }
        }
    }

    // MARK: - Notification Categories

    func registerNotificationCategories() {
        let walkAction = UNNotificationAction(
            identifier: "WALK_NOW",
            title: "我现在去走走 🚶",
            options: []
        )
        let snoozeAction = UNNotificationAction(
            identifier: "SNOOZE",
            title: "在忙，\(settings.snoozeDuration) 分钟后提醒我",
            options: []
        )
        let reminderCat = UNNotificationCategory(
            identifier: "REMINDER",
            actions: [walkAction, snoozeAction],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([reminderCat])
    }

    // MARK: - Status Item

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = menu
        refreshIcon()
    }

    func refreshIcon() {
        guard let btn = statusItem?.button else { return }
        let presentation = currentMenuStatusPresentation()
        btn.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        btn.title = presentation.menuBarTitle
        btn.image = nil
        btn.imagePosition = .noImage
        btn.contentTintColor = MenuBarTextContrastPolicy.usesSystemForeground(for: presentation.mode)
            ? nil
            : statusBarTextColor(for: presentation.mode)
    }

    func menuBarCountdownText() -> String? {
        if isPaused {
            return "--:--"
        }
        if appState == .breaking {
            return "\(breakRemainingSeconds)s"
        }

        switch effectiveWorkScheduleState {
        case .nonWorkday:
            return "休"
        case .beforeHours, .afterHours:
            return "--:--"
        case .quietHours:
            return "免"
        case .active:
            break
        }

        switch appState {
        case .counting:
            return formattedCountdown(max(0, settings.workDurationMinutes * 60 - activeSeconds))
        case .waiting:
            return formattedCountdown(max(0, settings.snoozeDuration * 60 - waitingSeconds))
        case .breaking:
            return nil
        case .postLimit:
            return formattedCountdown(max(0, settings.workDurationMinutes * 60 - activeSeconds))
        }
    }

    func formattedCountdown(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    func currentMenuStatusPresentation() -> MenuStatusPresentation {
        MenuStatusPresentation(
            mode: currentMenuStatusMode(),
            countdownText: menuBarCountdownText() ?? "--:--",
            todayCount: stats.todayCount(),
            todayMinutes: stats.todayStandDurationMinutes(),
            responseRate: stats.todayReminders() > 0 ? Int(stats.todayCompletionRate() * 100) : nil
        )
    }

    func currentMenuStatusMode() -> MenuStatusMode {
        if isPaused { return .paused }
        if appState == .breaking { return .breaking }
        switch effectiveWorkScheduleState {
        case .nonWorkday:
            return .nonWorkday
        case .beforeHours:
            return .beforeHours
        case .afterHours:
            return .afterHours
        case .quietHours:
            return .quietHours
        case .active:
            break
        }
        switch appState {
        case .counting:
            return .working
        case .waiting:
            return .waiting
        case .breaking:
            return .breaking
        case .postLimit:
            return .silent
        }
    }

    func statusBarTextColor(for mode: MenuStatusMode) -> NSColor {
        switch mode {
        case .working:
            return UITheme.success
        case .waiting, .quietHours:
            return UITheme.warning
        case .breaking:
            return .systemBlue
        case .paused, .nonWorkday, .beforeHours, .afterHours, .silent:
            return .secondaryLabelColor
        }
    }

    // MARK: - Menu Build

    func buildMenu() {
        menu.removeAllItems()
        menu.delegate = self

        dashboardItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        configureDashboardView()
        dashboardItem.view = dashboardView
        menu.addItem(dashboardItem)

        menu.addItem(.separator())

        workDurationMenuItem = NSMenuItem(title: "工作时长：\(settings.workDurationMinutes) 分钟", action: #selector(showTimerSettings), keyEquivalent: "")
        workDurationMenuItem.target = self
        menu.addItem(workDurationMenuItem)

        reminderStyleMenuItem = NSMenuItem(title: reminderStyleMenuTitle(), action: #selector(showReminderSettings), keyEquivalent: "")
        reminderStyleMenuItem.target = self
        menu.addItem(reminderStyleMenuItem)

        screenModeMenuItem = NSMenuItem(title: screenSelectionMenuTitle(), action: #selector(showDisplayScreenSettings), keyEquivalent: "")
        screenModeMenuItem.target = self
        menu.addItem(screenModeMenuItem)

        fixedScreenMenuItem = NSMenuItem(title: fixedScreenMenuTitle(), action: #selector(showFixedDisplayScreenSettings), keyEquivalent: "")
        fixedScreenMenuItem.target = self
        menu.addItem(fixedScreenMenuItem)
        fixedScreenMenuItem.isHidden = settings.screenSelectionMode != .fixedScreen

        snoozeMenuItem = NSMenuItem(title: snoozeMenuTitle(), action: #selector(showSnoozeSettings), keyEquivalent: "")
        snoozeMenuItem.target = self
        menu.addItem(snoozeMenuItem)

        retryMenuItem = NSMenuItem(title: retryMenuTitle(), action: #selector(showRetrySettings), keyEquivalent: "")
        retryMenuItem.target = self
        menu.addItem(retryMenuItem)

        workdayModeItem = NSMenuItem(title: "仅在中国法定工作日提醒", action: #selector(showWorkdayModeSettings), keyEquivalent: "")
        workdayModeItem.target = self
        workdayModeItem.state = settings.workdayModeEnabled ? .on : .off
        menu.addItem(workdayModeItem)

        pauseItem = NSMenuItem(title: "暂停提醒", action: #selector(togglePause), keyEquivalent: "p")
        pauseItem.target = self
        menu.addItem(pauseItem)

        if DeveloperMenuPolicy.shouldShowImmediateReminderTest {
            add("立即发送提醒（测试）", action: #selector(sendNow))
        }
        add("重置当前计时", action: #selector(resetCurrentTimer))

        menu.addItem(.separator())

        add("统计…", key: "s", action: #selector(showStats))
        add("设置…", key: ",", action: #selector(showSettings))
        add("关于 DingdingWalk", action: #selector(showAbout))

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 DingdingWalk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        updateDisplay()
    }

    // MARK: - Tick

    func startTicking() {
        tickTimer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateDisplay()
    }

    func configureDashboardView() {
        dashboardView.translatesAutoresizingMaskIntoConstraints = false
        dashboardView.wantsLayer = true
        dashboardView.addSubview(dashboardCardView)

        dashboardCardView.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.wantsLayer = true
        dashboardCardView.layer?.cornerRadius = 14
        dashboardCardView.layer?.borderWidth = 1

        dashboardEmojiLabel.font = NSFont.systemFont(ofSize: 30)
        dashboardEmojiLabel.alignment = .center
        dashboardEmojiLabel.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardEmojiLabel)

        dashboardTitleLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        dashboardTitleLabel.lineBreakMode = .byTruncatingTail
        dashboardTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardTitleLabel)

        dashboardDetailLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        dashboardDetailLabel.lineBreakMode = .byTruncatingTail
        dashboardDetailLabel.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardDetailLabel)

        dashboardCountdownLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 30, weight: .bold)
        dashboardCountdownLabel.alignment = .right
        dashboardCountdownLabel.lineBreakMode = .byTruncatingTail
        dashboardCountdownLabel.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardCountdownLabel)

        dashboardTodayLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        dashboardTodayLabel.lineBreakMode = .byTruncatingTail
        dashboardTodayLabel.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardTodayLabel)

        dashboardRestButton.bezelStyle = .rounded
        dashboardRestButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        dashboardRestButton.target = self
        dashboardRestButton.action = #selector(restNowFromMenu)
        dashboardRestButton.translatesAutoresizingMaskIntoConstraints = false
        dashboardCardView.addSubview(dashboardRestButton)

        NSLayoutConstraint.activate([
            dashboardView.widthAnchor.constraint(equalToConstant: 320),
            dashboardView.heightAnchor.constraint(equalToConstant: 126),

            dashboardCardView.topAnchor.constraint(equalTo: dashboardView.topAnchor, constant: 8),
            dashboardCardView.leadingAnchor.constraint(equalTo: dashboardView.leadingAnchor, constant: 10),
            dashboardCardView.trailingAnchor.constraint(equalTo: dashboardView.trailingAnchor, constant: -10),
            dashboardCardView.bottomAnchor.constraint(equalTo: dashboardView.bottomAnchor, constant: -8),

            dashboardEmojiLabel.topAnchor.constraint(equalTo: dashboardCardView.topAnchor, constant: 14),
            dashboardEmojiLabel.leadingAnchor.constraint(equalTo: dashboardCardView.leadingAnchor, constant: 16),
            dashboardEmojiLabel.widthAnchor.constraint(equalToConstant: 42),

            dashboardTitleLabel.topAnchor.constraint(equalTo: dashboardCardView.topAnchor, constant: 15),
            dashboardTitleLabel.leadingAnchor.constraint(equalTo: dashboardEmojiLabel.trailingAnchor, constant: 8),
            dashboardTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: dashboardCountdownLabel.leadingAnchor, constant: -10),

            dashboardDetailLabel.topAnchor.constraint(equalTo: dashboardTitleLabel.bottomAnchor, constant: 3),
            dashboardDetailLabel.leadingAnchor.constraint(equalTo: dashboardTitleLabel.leadingAnchor),
            dashboardDetailLabel.trailingAnchor.constraint(equalTo: dashboardCardView.trailingAnchor, constant: -16),

            dashboardCountdownLabel.topAnchor.constraint(equalTo: dashboardCardView.topAnchor, constant: 11),
            dashboardCountdownLabel.trailingAnchor.constraint(equalTo: dashboardCardView.trailingAnchor, constant: -16),
            dashboardCountdownLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 92),

            dashboardTodayLabel.leadingAnchor.constraint(equalTo: dashboardCardView.leadingAnchor, constant: 16),
            dashboardTodayLabel.trailingAnchor.constraint(lessThanOrEqualTo: dashboardRestButton.leadingAnchor, constant: -10),
            dashboardTodayLabel.bottomAnchor.constraint(equalTo: dashboardCardView.bottomAnchor, constant: -16),

            dashboardRestButton.trailingAnchor.constraint(equalTo: dashboardCardView.trailingAnchor, constant: -16),
            dashboardRestButton.centerYAnchor.constraint(equalTo: dashboardTodayLabel.centerYAnchor),
            dashboardRestButton.widthAnchor.constraint(equalToConstant: 72)
        ])

        applyDashboardTheme()
    }

    func tick() {
        handleDayBoundaryIfNeeded()
        guard !isPaused else { return }
        let idleSecs  = idle.secondsIdle()
        guard shouldAdvanceTimers else {
            updateDisplay()
            return
        }

        switch appState {
        case .counting:      tickCounting()
        case .waiting:       tickWaiting()
        case .breaking:      tickBreaking(idleSecs: idleSecs)
        case .postLimit:     tickPostLimit()
        }
        updateDisplay()
    }

    // MARK: - State Ticks

    func tickCounting() {
        activeSeconds += 1
        if activeSeconds >= settings.intervalMinutes * 60 {
            activeSeconds = 0
            enterWaiting(resetRetry: retryCount == 0)
        }
    }

    func tickWaiting() {
        waitingSeconds += 1
        if waitingSeconds >= settings.snoozeDuration * 60 {
            waitingSeconds = 0
            if deferredReminderPending {
                presentDeferredReminder()
            } else {
                handleNoAction()
            }
        }
    }

    func tickBreaking(idleSecs: TimeInterval) {
        let isUserActive = idleSecs < 3
        breakUserActiveWarning = isUserActive && breakRemainingSeconds > 0
        cycle.tickBreak(isUserActive: isUserActive)

        if breakRemainingSeconds <= 0 {
            completeBreak()
        }
    }

    func tickPostLimit() {
        activeSeconds += 1
        if activeSeconds >= settings.intervalMinutes * 60 {
            activeSeconds = 0
            enterWaiting(resetRetry: retryCount == 0)
        }
    }

    // MARK: - State Transitions

    func enterWaiting(resetRetry: Bool = false) {
        cycle.beginWaiting(resetRetry: resetRetry, deferredReminderPending: false)
        if cycle.hasReachedRetryLimit(maxRetryCount: settings.maxRetryCount) {
            enterBreak()
            return
        }
        stats.recordReminder()
        presentReminderWindow(isRetry: false)
        refreshIcon()
    }

    func presentDeferredReminder() {
        cycle.presentDeferredReminder()
        stats.recordReminder()
        presentReminderWindow(isRetry: true)
        refreshIcon()
    }

    func enterBreak() {
        if appState != .breaking || breakRemainingSeconds <= 0 {
            cycle.beginBreak(durationSeconds: settings.walkConfirmSeconds)
        } else {
            waitingSeconds = 0
            breakSkipCount = 0
            deferredReminderPending = false
        }
        breakStartedAt = Date()
        breakUserActiveWarning = false
        cancelReminderNotification()
        presentBreakWindow()
        refreshIcon()
    }

    func enterCounting(clearRetry: Bool = false) {
        cycle.resetToCounting(clearRetry: clearRetry)
        breakStartedAt = nil
        breakUserActiveWarning = false
        refreshIcon()
    }

    // MARK: - No-Action Handler

    func handleNoAction() {
        let limit = settings.maxRetryCount
        switch cycle.registerIgnoredReminder(maxRetryCount: limit) {
        case .limitReached, .deferred:
            stats.recordReminder()
            presentReminderWindow(isRetry: true)
        }
    }

    // MARK: - Notifications

    func sendReminderNotification(isRetry: Bool = false) {
        let token = UUID().uuidString          // 每次调用生成全局唯一 token
        currentNotificationToken = token       // 记录当前有效 token

        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [reminderID])

        let content = UNMutableNotificationContent()
        content.title = isRetry ? "还没起来呢，再提醒你一次 🔔" : "起来走走吧！🚶"
        content.body = String(format: settings.reminderBody, settings.workDurationMinutes)
        content.categoryIdentifier = "REMINDER"
        content.sound = UNNotificationSound(named: UNNotificationSoundName("\(settings.selectedSound).aiff"))
        content.userInfo = ["token": token]

        let req = UNNotificationRequest(identifier: reminderID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func cancelReminderNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [reminderID])
    }

    // MARK: - Notification Actions

    func handleWalkNow() {
        guard appState == .counting || appState == .waiting || appState == .postLimit else { return }
        stats.recordWalkIntent()
        enterBreak()
        updateDisplay()
    }

    func handleSnooze() {
        guard appState == .waiting else { return }
        let limit = settings.maxRetryCount
        switch cycle.deferReminder(maxRetryCount: limit) {
        case .limitReached:
            cycle.beginBreak(durationSeconds: settings.walkConfirmSeconds)
            enterBreak()
        case .deferred:
            reminderWC?.closeReminder()
        }
        updateDisplay()
    }

    func handleTemporaryWork() {
        guard appState == .breaking else { return }
        let limit = settings.maxRetryCount
        switch cycle.deferReminder(maxRetryCount: limit) {
        case .limitReached:
            cycle.beginBreak(durationSeconds: settings.walkConfirmSeconds)
            enterBreak()
        case .deferred:
            breakStartedAt = nil
            breakUserActiveWarning = false
            reminderWC?.closeReminder()
        }
        updateDisplay()
    }

    func handleSkipBreak() {
        guard appState == .breaking else { return }
        if cycle.registerBreakSkip(requiredClicks: breakSkipRequiredClicks) {
            cycle.resetToCounting(clearRetry: false)
            breakStartedAt = nil
            breakUserActiveWarning = false
            reminderWC?.closeReminder()
            cancelReminderNotification()
        } else {
            presentBreakWindow()
        }
        updateDisplay()
    }

    func completeBreak() {
        let duration = breakStartedAt.map { max(settings.walkConfirmSeconds, Int(Date().timeIntervalSince($0))) } ?? settings.walkConfirmSeconds
        stats.recordStandWithDuration(duration)
        updateTodayDisplay()
        reminderWC?.closeReminder()
        cancelReminderNotification()
        cycle.completeBreak()
        breakStartedAt = nil
        breakUserActiveWarning = false
        refreshIcon()
    }

    // MARK: - Display

    func updateDisplay() {
        refreshIcon()
        updateCountdownDisplay()
        updateTodayDisplay()
        settingsWC?.refreshStatusDisplay()
        if appState == .breaking {
            updateBreakWindowIfVisible()
        } else {
            reminderWC?.update(status: currentStatusSummary())
        }
    }

    func updateCountdownDisplay() {
        updateDashboard(with: currentMenuStatusPresentation())
    }

    func updateDashboard(with presentation: MenuStatusPresentation) {
        dashboardEmojiLabel.stringValue = presentation.emoji
        dashboardTitleLabel.stringValue = presentation.title
        dashboardDetailLabel.stringValue = presentation.detail
        dashboardCountdownLabel.stringValue = presentation.countdownText
        dashboardTodayLabel.stringValue = presentation.todaySummary
        let showRestButton = presentation.showsRestButton
        dashboardRestButton.isHidden = !showRestButton
        dashboardRestButton.isEnabled = showRestButton
        applyDashboardTheme()
    }

    func applyDashboardTheme() {
        let appearance = NSApp.effectiveAppearance
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        dashboardCardView.layer?.backgroundColor = (
            dark
                ? NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.13, alpha: 0.96)
                : NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.91, alpha: 0.98)
        ).cgColor
        dashboardCardView.layer?.borderColor = (
            dark
                ? NSColor(calibratedWhite: 1, alpha: 0.12)
                : NSColor(calibratedRed: 0.19, green: 0.31, blue: 0.23, alpha: 0.16)
        ).cgColor
        dashboardTitleLabel.textColor = .labelColor
        dashboardDetailLabel.textColor = .secondaryLabelColor
        dashboardCountdownLabel.textColor = .labelColor
        dashboardTodayLabel.textColor = .secondaryLabelColor
        dashboardRestButton.contentTintColor = dark ? UITheme.successSoft : UITheme.success
    }

    func updateTodayDisplay() {
        updateDashboard(with: currentMenuStatusPresentation())
    }

    // MARK: - Menu Actions

    @objc func togglePause() {
        isPaused.toggle()
        pauseItem.title = isPaused ? "恢复提醒" : "暂停提醒"
        if isPaused, appState != .breaking { cancelReminderNotification() }
        updateDisplay()
    }

    @objc func showTimerSettings() {
        openSettings(for: .workDuration)
    }

    @objc func showReminderSettings() {
        openSettings(for: .reminderPosition)
    }

    @objc func showDisplayScreenSettings() {
        openSettings(for: .displayScreen)
    }

    @objc func showFixedDisplayScreenSettings() {
        openSettings(for: .fixedDisplayScreen)
    }

    @objc func showSnoozeSettings() {
        openSettings(for: .snoozeDuration)
    }

    @objc func showRetrySettings() {
        openSettings(for: .retryCount)
    }

    @objc func showWorkdayModeSettings() {
        openSettings(for: .workdayMode)
    }

    @objc func resetCurrentTimer() {
        activeSeconds = 0
        waitingSeconds = 0
        retryCount = 0
        reminderWC?.closeReminder()
        cancelReminderNotification()
        enterCounting(clearRetry: true)
        updateDisplay()
    }

    @objc func restNowFromMenu() {
        guard MenuRestActionPolicy.canStartRest(
            isPaused: isPaused,
            appState: appState,
            workScheduleState: effectiveWorkScheduleState
        ) else { return }
        handleWalkNow()
        updateDisplay()
    }

    func snoozeMenuTitle() -> String {
        "临时工作/稍后提醒间隔：\(settings.snoozeDuration) 分钟"
    }

    func retryMenuTitle() -> String {
        let count = settings.maxRetryCount
        return "最多重复提醒次数：\(count == 0 ? "一直提醒" : "\(count) 次")"
    }

    func reminderStyleMenuTitle() -> String {
        switch settings.reminderStyle {
        case .center:
            return "提醒位置：居中提醒"
        case .topRight:
            return "提醒位置：右上角提醒"
        }
    }

    func screenSelectionMenuTitle() -> String {
        switch settings.screenSelectionMode {
        case .followMouse:
            return "显示屏幕：跟随鼠标所在屏幕"
        case .fixedScreen:
            return "显示屏幕：固定显示屏幕"
        }
    }

    func fixedScreenMenuTitle() -> String {
        "固定屏幕选择"
    }

    @objc func changeSound(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        settings.selectedSound = name
        sender.menu?.items.forEach { $0.state = $0.representedObject as? String == name ? .on : .off }
        NSSound(named: NSSound.Name(name))?.play()
    }

    @objc func customizeMessage() {
        let alert = NSAlert()
        alert.messageText = "自定义提醒文字"
        alert.informativeText = "支持 %d 作为分钟数占位符"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = settings.reminderBody
        alert.accessoryView = field
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty {
            settings.reminderBody = field.stringValue
        }
    }

    @objc func showAbout() {
        let alert = NSAlert()
        alert.messageText = "关于 DingdingWalk"
        alert.informativeText = "DingdingWalk 是一个菜单栏久坐提醒工具，支持工作时长、法定工作日模式和多屏提醒策略。"
        alert.addButton(withTitle: "知道了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func sendNow() {
        enterWaiting(resetRetry: retryCount == 0)
    }

    @objc func showStats() {
        if statsWC == nil { statsWC = StatsWindowController() }
        statsWC?.refresh()
        statsWC?.showWindow(nil)
        statsWC?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showSettings() {
        openSettings(tab: nil)
    }

    func openSettings(tab: SettingsTab?) {
        if settingsWC == nil {
            let controller = SettingsWindowController()
            controller.onSettingsChanged = { [weak self] in
                self?.applySettingsRefresh(resetTimer: false)
            }
            controller.onResetCurrentTimerRequested = { [weak self] in
                self?.resetCurrentTimer()
            }
            controller.onHolidayRefreshRequested = { [weak self] in
                await self?.refreshHolidayDataFromRemote() ?? "未执行更新"
            }
            controller.onTemporaryRunTodayRequested = { [weak self] in
                self?.enableTemporaryRunToday()
            }
            controller.currentStatusProvider = { [weak self] in
                self?.currentStatusSummary() ?? ""
            }
            controller.onStatsRequested = { [weak self] in
                self?.showStats()
            }
            controller.onAboutRequested = { [weak self] in
                self?.showAbout()
            }
            controller.onOnboardingRequested = { [weak self] in
                self?.showWelcome()
            }
            controller.onReminderPreviewRequested = { [weak self] in
                self?.previewReminderWindow()
            }
            settingsWC = controller
        }
        if let tab {
            settingsWC?.showTab(tab)
        } else {
            settingsWC?.showWindow(nil)
        }
    }

    func openSettings(for shortcut: MenuSettingsShortcut) {
        switch shortcut.destination {
        case .general:
            openSettings(tab: .general)
        case .reminder:
            openSettings(tab: .reminder)
        case .workArrangement:
            openSettings(tab: .workArrangement)
        }
    }

    func showWelcome() {
        if let existingWindow = welcomeWC?.window, existingWindow.isVisible {
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let controller = WelcomeWindowController()
        controller.onFinish = { [weak self] openSettings in
            guard let self else { return }
            self.applySettingsRefresh(resetTimer: true)
            if openSettings {
                self.openSettings(tab: .general)
            }
        }
        controller.onSkip = { [weak self] in
            self?.applySettingsRefresh(resetTimer: false)
        }
        welcomeWC = controller
        welcomeWC?.showWindow(nil)
        welcomeWC?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func reminderWindowController() -> ReminderWindowController {
        if reminderWC == nil {
            let controller = ReminderWindowController()
            controller.onWalk = { [weak self] in
                self?.handleWalkNow()
            }
            controller.onSnooze = { [weak self] in
                self?.handleSnooze()
            }
            controller.onSkipBreak = { [weak self] in
                self?.handleSkipBreak()
            }
            controller.onTemporaryWork = { [weak self] in
                self?.handleTemporaryWork()
            }
            reminderWC = controller
        }
        return reminderWC!
    }

    func presentReminderWindow(isRetry: Bool) {
        guard appState == .waiting else { return }
        let controller = reminderWindowController()
        let title = isRetry ? "再休息一下" : "该休息了"
        let message = String(format: settings.reminderBody, settings.workDurationMinutes)
        controller.configure(title: title, message: message, snoozeTitle: "在忙，\(settings.snoozeDuration) 分钟后提醒我")
        controller.setAccent(
            waiting: isRetry || appState == .waiting,
            hint: settings.workDurationMinutes == settings.intervalMinutes
                ? "Next mode change requires reset"
                : "Position applies on next reminder"
        )
        controller.show(on: targetScreenForReminder(), style: settings.reminderStyle)

        if settings.ntfyEnabled {
            let pushTitle = "DingdingWalk"
            let pushBody = String(format: settings.ntfyMessage, settings.workDurationMinutes)
            let pusher = ntfyPusher
            let server = settings.ntfyServer
            let topic = settings.ntfyTopic
            let priority = settings.ntfyPriority
            Task {
                try? await pusher.push(
                    server: server, topic: topic,
                    title: pushTitle, body: pushBody, priority: priority
                )
            }
        }
    }

    func previewReminderWindow() {
        let controller = reminderWindowController()
        let message = String(format: settings.reminderBody, settings.workDurationMinutes)
        controller.configurePreview(title: "提醒预览", message: message, snoozeTitle: "在忙，\(settings.snoozeDuration) 分钟后提醒我")
        controller.setAccent(waiting: false, hint: "Preview reminder without changing timers")
        controller.show(on: targetScreenForReminder(), style: settings.reminderStyle)
    }

    func presentBreakWindow() {
        guard appState == .breaking else { return }
        let controller = reminderWindowController()
        configureBreakWindow(controller)
        controller.show(on: targetScreenForReminder(), style: settings.reminderStyle)
    }

    func updateBreakWindowIfVisible() {
        guard appState == .breaking, let controller = reminderWC else { return }
        configureBreakWindow(controller)
    }

    func configureBreakWindow(_ controller: ReminderWindowController) {
        let remaining = max(0, breakRemainingSeconds)
        let warning = breakUserActiveWarning ? "检测到操作，休息倒计时已暂停。离开键盘后继续计时。" : nil
        let limit = settings.maxRetryCount
        let canTemporarilyWork = limit == 0 || retryCount < limit
        controller.configureBreak(
            remainingSeconds: remaining,
            warning: warning,
            skipCount: breakSkipCount,
            skipNeeded: breakSkipRequiredClicks,
            temporaryWorkMinutes: settings.snoozeDuration,
            canTemporarilyWork: canTemporarilyWork
        )
        controller.setBreakAccent(warning: breakUserActiveWarning)
    }

    func targetScreenForReminder() -> NSScreen {
        switch settings.screenSelectionMode {
        case .followMouse:
            return screenContainingMouse() ?? NSScreen.main ?? NSScreen.screens.first!
        case .fixedScreen:
            if let identifier = settings.fixedScreenIdentifier,
               let screen = NSScreen.screens.first(where: { screenIdentifier(for: $0) == identifier }) {
                return screen
            }
            return NSScreen.main ?? NSScreen.screens.first!
        }
    }

    func screenContainingMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
    }

    func screenIdentifier(for screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return number.stringValue
    }

    @objc func handleWakeNotification(_ notification: Notification) {
        refreshWorkSchedule(force: true)
    }

    @objc func handleScreenLockedNotification(_ notification: Notification) {
        screenLockedAt = Date()
        screenLockPhase = appState
    }

    @objc func handleScreenUnlockedNotification(_ notification: Notification) {
        guard let lockedAt = screenLockedAt else { return }
        let phaseAtLock = screenLockPhase ?? appState
        screenLockedAt = nil
        screenLockPhase = nil
        let elapsed = Date().timeIntervalSince(lockedAt)
        if ScreenLockResetPolicy.shouldCountLockedTimeAsBreak(
            elapsedSeconds: elapsed,
            behavior: settings.screenLockBehavior,
            phaseAtLock: phaseAtLock
        ) {
            breakRemainingSeconds = ScreenLockResetPolicy.breakSecondsRemainingAfterUnlock(
                currentRemainingSeconds: breakRemainingSeconds,
                elapsedSeconds: elapsed
            )
            if breakRemainingSeconds <= 0 {
                completeBreak()
            } else {
                updateDisplay()
            }
            refreshWorkSchedule(force: true)
            return
        }

        guard ScreenLockResetPolicy.shouldResetTimer(
            elapsedSeconds: elapsed,
            behavior: settings.screenLockBehavior,
            isManuallyPaused: isPaused
        ) else { return }

        resetCurrentTimer()
        refreshWorkSchedule(force: true)
    }

    func loadHolidayOverrides() {
        let overrides = holidayDataStore.loadAll()
        workdayCalendar.applyOverrides(overrides)
        settingsWC?.applyHolidayOverrides(overrides)
    }

    func refreshHolidayDataFromRemote() async -> String {
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        let years = [currentYear, currentYear + 1]
        var updatedYears: [Int] = []
        var failedMessages: [String] = []
        var unpublishedYears: [Int] = []

        for year in years {
            do {
                _ = try await holidayDataStore.fetchAndStore(year: year)
                updatedYears.append(year)
            } catch {
                if ChinaHolidayDataStoreError.isUnpublishedYearError(error) {
                    unpublishedYears.append(year)
                    continue
                }
                failedMessages.append("\(year)：\(error.localizedDescription)")
            }
        }

        if !updatedYears.isEmpty {
            await MainActor.run {
                self.loadHolidayOverrides()
                self.refreshWorkSchedule(force: true)
                self.updateDisplay()
            }
            let updatedText = updatedYears.map(String.init).joined(separator: " / ")
            if failedMessages.isEmpty {
                return HolidayRefreshPolicy.manualRefreshSuccessMessage(
                    currentYear: currentYear,
                    updatedYears: updatedYears,
                    unpublishedYears: unpublishedYears
                )
            }
            let unpublishedText = unpublishedYears.map { "\($0) 数据暂未发布" }.joined(separator: "；")
            if !unpublishedText.isEmpty {
                return "已更新 \(updatedText)，\(unpublishedText)，部分年份失败：\(failedMessages.joined(separator: "；"))"
            }
            return "已更新 \(updatedText)，部分年份失败：\(failedMessages.joined(separator: "；"))"
        }

        if !unpublishedYears.isEmpty && failedMessages.isEmpty {
            return unpublishedYears.map { "\($0) 年节假日数据暂未发布，继续使用内置/已缓存数据" }.joined(separator: "；")
        }

        return "远程更新失败，继续使用内置/已缓存节假日数据：\(failedMessages.joined(separator: "；"))"
    }

    func autoRefreshCurrentYearHolidayDataIfNeeded(now: Date = Date()) {
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: now)
        let cachedYears = Set(holidayDataStore.loadAll().keys)
        guard HolidayRefreshPolicy.shouldAutoRefresh(
            currentYear: currentYear,
            cachedYears: cachedYears,
            builtInYears: ChinaWorkdayCalendar.defaultYears
        ) else {
            return
        }
        guard lastHolidayAutoRefreshYear != currentYear else { return }
        lastHolidayAutoRefreshYear = currentYear

        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.holidayDataStore.fetchAndStore(year: currentYear)
                await MainActor.run {
                    self.loadHolidayOverrides()
                    self.refreshWorkSchedule(force: true)
                    self.updateDisplay()
                }
            } catch {
                // Automatic refresh is best-effort; settings refresh still shows detailed errors.
            }
        }
    }

    func applySettingsRefresh(resetTimer: Bool) {
        workDurationMenuItem.title = "工作时长：\(settings.workDurationMinutes) 分钟"
        reminderStyleMenuItem.title = reminderStyleMenuTitle()
        screenModeMenuItem.title = screenSelectionMenuTitle()
        fixedScreenMenuItem.title = fixedScreenMenuTitle()
        fixedScreenMenuItem.isHidden = settings.screenSelectionMode != .fixedScreen
        workdayModeItem.state = settings.workdayModeEnabled ? .on : .off
        snoozeMenuItem.title = snoozeMenuTitle()
        retryMenuItem.title = retryMenuTitle()
        registerNotificationCategories()
        refreshWorkSchedule(force: true)
        if resetTimer {
            activeSeconds = 0
        }
        updateDisplay()
    }

    func enableTemporaryRunToday() {
        let dayKey = workdayCalendar.dayKey(for: Date())
        bypassedWorkdayKey = dayKey
        settings.temporaryRunDayKey = dayKey
        refreshWorkSchedule(force: true)
        updateDisplay()
    }

    func handleDayBoundaryIfNeeded() {
        autoRefreshCurrentYearHolidayDataIfNeeded()
        refreshWorkSchedule()
    }

    var shouldAdvanceTimers: Bool {
        if appState == .breaking {
            return true
        }
        if case .active = effectiveWorkScheduleState {
            return true
        }
        return false
    }

    func scheduleEvaluator() -> WorkScheduleEvaluator {
        WorkScheduleEvaluator(
            configuration: settings.workScheduleConfiguration,
            holidayCalendar: workdayCalendar
        )
    }

    func refreshWorkSchedule(force: Bool = false) {
        let now = Date()
        let dayKey = workdayCalendar.dayKey(for: now)
        if bypassedWorkdayKey != dayKey {
            bypassedWorkdayKey = nil
            settings.temporaryRunDayKey = nil
        }

        let evaluator = scheduleEvaluator()
        let newState = evaluator.state(at: now, bypassWorkday: isBypassedToday(date: now))
        let statusKey = "\(dayKey)-\(String(describing: newState))"
        guard force || statusKey != lastWorkScheduleStatusKey else { return }

        let previousState = currentWorkScheduleState
        currentWorkScheduleState = newState
        lastWorkScheduleStatusKey = statusKey

        switch evaluator.transition(from: previousState, to: newState) {
        case .continueTimers:
            break
        case .freezeTimers:
            if appState != .breaking {
                reminderWC?.closeReminder()
                cancelReminderNotification()
            }
            if appState == .waiting || appState == .postLimit {
                enterCounting()
            }
        case .resetAndResume:
            if appState != .breaking {
                activeSeconds = 0
                waitingSeconds = 0
                retryCount = 0
                reminderWC?.closeReminder()
                cancelReminderNotification()
                enterCounting(clearRetry: true)
            }
        case .resetAndFreeze:
            if appState != .breaking {
                activeSeconds = 0
                waitingSeconds = 0
                retryCount = 0
                reminderWC?.closeReminder()
                cancelReminderNotification()
                if appState == .waiting || appState == .postLimit {
                    enterCounting(clearRetry: true)
                }
            }
        }
        refreshIcon()
    }

    var effectiveWorkScheduleState: WorkScheduleState {
        currentWorkScheduleState ?? scheduleEvaluator().state(at: Date(), bypassWorkday: isBypassedToday(date: Date()))
    }

    func isBypassedToday(date: Date) -> Bool {
        bypassedWorkdayKey == workdayCalendar.dayKey(for: date)
    }

    func format(time: TimeOfDay) -> String {
        String(format: "%02d:%02d", time.hour, time.minute)
    }

    func currentStatusSummary() -> String {
        if isPaused {
            return "已暂停，恢复后继续当前轮次"
        }
        if appState == .breaking {
            let remaining = max(0, breakRemainingSeconds)
            return breakUserActiveWarning
                ? String(format: "休息中，检测到操作，倒计时暂停在 %02d:%02d", remaining / 60, remaining % 60)
                : String(format: "休息中，剩余 %02d:%02d", remaining / 60, remaining % 60)
        }

        switch effectiveWorkScheduleState {
        case .nonWorkday:
            return "今日非工作日，不自动提醒"
        case .beforeHours(let nextStart):
            return "当前未到上班时间，\(format(time: nextStart)) 后开始提醒"
        case .afterHours:
            return "当前已过下班时间，今天不再提醒"
        case .quietHours:
            return "当前处于免提醒时段"
        case .active:
            break
        }

        switch appState {
        case .counting:
            let remaining = max(0, settings.workDurationMinutes * 60 - activeSeconds)
            return String(format: "工作中，本轮剩余 %02d:%02d", remaining / 60, remaining % 60)
        case .waiting:
            let remaining = max(0, settings.snoozeDuration * 60 - waitingSeconds)
            return String(format: "等待响应，稍后提醒剩余 %02d:%02d", remaining / 60, remaining % 60)
        case .breaking:
            let remaining = max(0, breakRemainingSeconds)
            return breakUserActiveWarning
                ? String(format: "休息中，检测到操作，倒计时暂停在 %02d:%02d", remaining / 60, remaining % 60)
                : String(format: "休息中，剩余 %02d:%02d", remaining / 60, remaining % 60)
        case .postLimit:
            let remaining = max(0, settings.workDurationMinutes * 60 - activeSeconds)
            return String(format: "静默模式，下轮提醒剩余 %02d:%02d", remaining / 60, remaining % 60)
        }
    }

    func countdownAttributedText(_ text: String, color: NSColor) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .bold),
                .foregroundColor: color
            ]
        )
    }

    func menuHeaderItem(_ title: String, subtitle: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    func showPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "需要通知权限"
        alert.informativeText = "请前往「系统设置 → 通知 → DingdingWalk」开启通知权限。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "忽略")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.notifications")!)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let incomingToken = response.notification.request.content.userInfo["token"] as? String
        DispatchQueue.main.async {
            // token 必须存在且与当前一致，否则是过期通知，直接丢弃
            guard incomingToken == self.currentNotificationToken,
                  !self.currentNotificationToken.isEmpty else { return }
            switch response.actionIdentifier {
            case "WALK_NOW": self.handleWalkNow()
            case "SNOOZE":   self.handleSnooze()
            default:         self.presentReminderWindow(isRetry: true)
            }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // MARK: - Menu Builder Helpers

    @discardableResult
    func add(_ title: String, key: String = "", action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        menu.addItem(it)
        return it
    }

    func item(_ title: String, enabled: Bool) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.isEnabled = enabled
        return it
    }

}

// MARK: - Entry Point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
