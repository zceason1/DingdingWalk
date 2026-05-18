import Cocoa

func presentStatsResetConfirmation(from window: NSWindow?, onConfirm: @escaping () -> Void) {
    let alert = NSAlert()
    alert.messageText = "清空统计数据？"
    alert.informativeText = "这会清除今日和历史统计记录，并从 0 重新开始计算。此操作无法撤销。"
    alert.alertStyle = .warning
    alert.addButton(withTitle: "清空")
    alert.addButton(withTitle: "取消")

    if let window {
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                onConfirm()
            }
        }
    } else if alert.runModal() == .alertFirstButtonReturn {
        onConfirm()
    }
}

// MARK: - Bar Chart View

class BarChartView: NSView {

    var data: [(date: String, count: Int)] = [] { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !data.isEmpty else { return }

        let maxCount = max(data.map(\.count).max() ?? 1, 1)
        let barAreaH = bounds.height - 44
        let barW     = bounds.width / CGFloat(data.count)
        let pad: CGFloat = 6

        for (i, item) in data.enumerated() {
            let x = CGFloat(i) * barW + pad
            let w = barW - pad * 2
            let fillRatio = CGFloat(item.count) / CGFloat(maxCount)
            let barH = max(fillRatio * barAreaH, item.count > 0 ? 4 : 0)
            let y: CGFloat = 28

            // 背景槽
            let bgPath = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: barAreaH), xRadius: 4, yRadius: 4)
            UITheme.panelBorderStrong.setFill(); bgPath.fill()

            // 填充
            if item.count > 0 {
                let fillPath = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: barH), xRadius: 4, yRadius: 4)
                UITheme.success.setFill(); fillPath.fill()
            }

            // 数量标签
            if item.count > 0 {
                let s = "\(item.count)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: NSColor.labelColor
                ]
                let sz = s.size(withAttributes: attrs)
                s.draw(at: NSPoint(x: x + (w - sz.width)/2, y: y + barH + 2), withAttributes: attrs)
            }

            // 日期标签
            let dayAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
            let dayLabel = shortDay(from: item.date) as NSString
            let daySz = dayLabel.size(withAttributes: dayAttrs)
            dayLabel.draw(at: NSPoint(x: x + (w - daySz.width)/2, y: 6), withAttributes: dayAttrs)
        }
    }

    private func shortDay(from str: String) -> String {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        guard let date = fmt.date(from: str) else { return str }
        let cal = Calendar.current
        if cal.isDateInToday(date)     { return "今天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        let days = ["","周日","周一","周二","周三","周四","周五","周六"]
        return days[cal.component(.weekday, from: date)]
    }
}

// MARK: - Stats Window Controller

class StatsWindowController: NSWindowController {

    private var chartView:       BarChartView!
    private var todayLabel:      NSTextField!
    private var streakLabel:     NSTextField!
    private var totalLabel:      NSTextField!
    private var responseLabel:   NSTextField!
    private var responseBar:     NSProgressIndicator!
    private var responseDesc:    NSTextField!
    private var resetButton:     NSButton!

    convenience init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 468, height: 472),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "活动概览"
        win.isReleasedWhenClosed = false
        win.center()
        self.init(window: win)
        buildUI()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(statsDidReset),
            name: .dingdingWalkStatsDidReset,
            object: nil
        )
    }

    private func buildUI() {
        guard let cv = window?.contentView else { return }
        let root = NSVisualEffectView(frame: cv.bounds)
        root.autoresizingMask = [.width, .height]
        root.material = UITheme.sidebarMaterial
        root.blendingMode = .behindWindow
        root.state = .active
        root.wantsLayer = true
        cv.addSubview(root)

        let accent = NSView()
        accent.wantsLayer = true
        accent.layer?.backgroundColor = UITheme.accentLine.cgColor
        accent.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(accent)

        let badge = label("ACTIVITY OVERVIEW", size: 11, color: UITheme.success)
        badge.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        badge.alignment = .center
        badge.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(badge)

        let title = label("最近表现", size: 28, color: .labelColor, bold: true)
        title.alignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(title)

        let subtitle = label("快速查看今天的活动情况、最近 7 天节奏和今日累计站立时长。", size: 13, color: .secondaryLabelColor)
        subtitle.alignment = .center
        subtitle.maximumNumberOfLines = 2
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(subtitle)

        // ── 顶部三卡片 ──
        let row = NSStackView()
        row.orientation = .horizontal
        row.distribution = .fillEqually
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(row)

        let (c1, l1) = makeCard(title: "今日活动", unit: "次",  color: UITheme.success)
        let (c2, l2) = makeCard(title: "连续活跃", unit: "天",  color: UITheme.warning)
        let (c3, l3) = makeCard(title: "今日时长", unit: "分钟", color: .systemBlue)
        todayLabel = l1; streakLabel = l2; totalLabel = l3
        row.addArrangedSubview(c1); row.addArrangedSubview(c2); row.addArrangedSubview(c3)

        // ── 响应率 ──
        let responseCard = makePanel()
        responseCard.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(responseCard)

        let responseTitle = label("今日响应率", size: 12, color: .secondaryLabelColor)
        responseTitle.translatesAutoresizingMaskIntoConstraints = false
        responseCard.addSubview(responseTitle)

        responseLabel = label("- %", size: 26, color: .labelColor, bold: true)
        responseLabel.translatesAutoresizingMaskIntoConstraints = false
        responseCard.addSubview(responseLabel)

        responseBar = NSProgressIndicator()
        responseBar.style = .bar
        responseBar.isIndeterminate = false
        responseBar.minValue = 0
        responseBar.maxValue = 100
        responseBar.doubleValue = 0
        responseBar.controlTint = .blueControlTint
        responseBar.translatesAutoresizingMaskIntoConstraints = false
        responseCard.addSubview(responseBar)

        responseDesc = label("今日暂无提醒记录", size: 11, color: .tertiaryLabelColor)
        responseDesc.translatesAutoresizingMaskIntoConstraints = false
        responseCard.addSubview(responseDesc)

        // ── 图表区 ──
        let chartPanel = makePanel()
        chartPanel.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(chartPanel)

        let chartTitle = label("最近 7 天活动节奏", size: 13, color: .labelColor, bold: true)
        chartTitle.translatesAutoresizingMaskIntoConstraints = false
        chartPanel.addSubview(chartTitle)

        resetButton = NSButton(title: "清空统计...", target: self, action: #selector(confirmResetStats))
        resetButton.bezelStyle = .rounded
        resetButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        resetButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 92).isActive = true
        chartPanel.addSubview(resetButton)

        let chartSubtitle = label("更高的柱子表示当天完成了更多次起身活动。", size: 11, color: .tertiaryLabelColor)
        chartSubtitle.translatesAutoresizingMaskIntoConstraints = false
        chartPanel.addSubview(chartSubtitle)

        chartView = BarChartView()
        chartView.translatesAutoresizingMaskIntoConstraints = false
        chartPanel.addSubview(chartView)

        // ── 约束 ──
        NSLayoutConstraint.activate([
            accent.topAnchor.constraint(equalTo: root.topAnchor),
            accent.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            accent.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            accent.heightAnchor.constraint(equalToConstant: 6),

            badge.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
            badge.centerXAnchor.constraint(equalTo: root.centerXAnchor),

            title.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 10),
            title.centerXAnchor.constraint(equalTo: root.centerXAnchor),

            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            subtitle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 42),
            subtitle.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -42),

            row.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 20),
            row.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            row.heightAnchor.constraint(equalToConstant: 90),

            responseCard.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 12),
            responseCard.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            responseCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            responseCard.heightAnchor.constraint(equalToConstant: 84),

            responseTitle.topAnchor.constraint(equalTo: responseCard.topAnchor, constant: 12),
            responseTitle.leadingAnchor.constraint(equalTo: responseCard.leadingAnchor, constant: 16),

            responseLabel.centerYAnchor.constraint(equalTo: responseCard.centerYAnchor),
            responseLabel.leadingAnchor.constraint(equalTo: responseCard.leadingAnchor, constant: 16),

            responseBar.centerYAnchor.constraint(equalTo: responseCard.centerYAnchor),
            responseBar.leadingAnchor.constraint(equalTo: responseLabel.trailingAnchor, constant: 12),
            responseBar.trailingAnchor.constraint(equalTo: responseDesc.leadingAnchor, constant: -10),

            responseDesc.centerYAnchor.constraint(equalTo: responseCard.centerYAnchor),
            responseDesc.trailingAnchor.constraint(equalTo: responseCard.trailingAnchor, constant: -16),
            responseDesc.widthAnchor.constraint(lessThanOrEqualToConstant: 148),

            chartPanel.topAnchor.constraint(equalTo: responseCard.bottomAnchor, constant: 12),
            chartPanel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            chartPanel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            chartPanel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),

            chartTitle.topAnchor.constraint(equalTo: chartPanel.topAnchor, constant: 14),
            chartTitle.leadingAnchor.constraint(equalTo: chartPanel.leadingAnchor, constant: 16),
            chartTitle.trailingAnchor.constraint(lessThanOrEqualTo: resetButton.leadingAnchor, constant: -10),

            resetButton.centerYAnchor.constraint(equalTo: chartTitle.centerYAnchor),
            resetButton.trailingAnchor.constraint(equalTo: chartPanel.trailingAnchor, constant: -16),

            chartSubtitle.topAnchor.constraint(equalTo: chartTitle.bottomAnchor, constant: 4),
            chartSubtitle.leadingAnchor.constraint(equalTo: chartPanel.leadingAnchor, constant: 16),
            chartSubtitle.trailingAnchor.constraint(equalTo: chartPanel.trailingAnchor, constant: -16),

            chartView.topAnchor.constraint(equalTo: chartSubtitle.bottomAnchor, constant: 10),
            chartView.leadingAnchor.constraint(equalTo: chartPanel.leadingAnchor, constant: 12),
            chartView.trailingAnchor.constraint(equalTo: chartPanel.trailingAnchor, constant: -12),
            chartView.bottomAnchor.constraint(equalTo: chartPanel.bottomAnchor, constant: -12),
        ])
    }

    func refresh() {
        let s = StatsManager.shared
        todayLabel.stringValue  = "\(s.todayCount())"
        streakLabel.stringValue = "\(s.currentStreak())"

        totalLabel.stringValue = "\(s.todayStandDurationMinutes())"

        let reminders = s.todayReminders()
        let stands    = s.todayCount()
        let rate      = s.todayCompletionRate()

        if reminders > 0 {
            let pct = Int(rate * 100)
            responseLabel.stringValue = "\(pct)%"
            responseBar.doubleValue   = Double(pct)
            responseDesc.stringValue  = "提醒 \(reminders) 次，完成 \(stands) 次"
        } else {
            responseLabel.stringValue = "-%"
            responseBar.doubleValue   = 0
            responseDesc.stringValue  = "今日暂无提醒记录"
        }

        chartView.data = s.recentDays(7)
    }

    @objc private func confirmResetStats() {
        presentStatsResetConfirmation(from: window) { [weak self] in
            StatsManager.shared.resetAll()
            self?.refresh()
        }
    }

    @objc private func statsDidReset() {
        refresh()
    }

    override func showWindow(_ sender: Any?) {
        refresh()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Helpers

    private func makeCard(title: String, unit: String, color: NSColor) -> (NSView, NSTextField) {
        let card = makePanel()

        let titleLbl = label(title, size: 11, color: .secondaryLabelColor)
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let valueLbl = NSTextField(labelWithString: "0")
        valueLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 30, weight: .bold)
        valueLbl.textColor = color
        valueLbl.translatesAutoresizingMaskIntoConstraints = false

        let unitLbl = label(unit, size: 12, color: .secondaryLabelColor)
        unitLbl.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(titleLbl); card.addSubview(valueLbl); card.addSubview(unitLbl)

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            titleLbl.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            valueLbl.centerXAnchor.constraint(equalTo: card.centerXAnchor, constant: -8),
            valueLbl.centerYAnchor.constraint(equalTo: card.centerYAnchor, constant: 6),
            unitLbl.leadingAnchor.constraint(equalTo: valueLbl.trailingAnchor, constant: 2),
            unitLbl.lastBaselineAnchor.constraint(equalTo: valueLbl.lastBaselineAnchor, constant: -4),
        ])
        return (card, valueLbl)
    }

    private func makePanel() -> NSView {
        let panel = NSView()
        panel.wantsLayer = true
        panel.layer?.backgroundColor = UITheme.panelFill.cgColor
        panel.layer?.cornerRadius = 18
        panel.layer?.borderWidth = 1
        panel.layer?.borderColor = UITheme.panelBorder.cgColor
        return panel
    }

    private func label(_ text: String, size: CGFloat, color: NSColor, bold: Bool = false) -> NSTextField {
        let tf = NSTextField(labelWithString: text)
        tf.font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        tf.textColor = color
        tf.isEditable = false
        tf.isBordered = false
        tf.backgroundColor = .clear
        return tf
    }
}
