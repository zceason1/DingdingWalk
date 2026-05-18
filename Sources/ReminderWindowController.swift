import Cocoa
import QuartzCore

final class ReminderWindowController: NSWindowController {
    static let windowSize = CGSize(width: 500, height: 440)

    var onWalk: (() -> Void)?
    var onSnooze: (() -> Void)?
    var onSkipBreak: (() -> Void)?
    var onTemporaryWork: (() -> Void)?

    private enum DisplayMode {
        case reminder
        case preview
        case breaking
    }

    private let badgeLabel = NSTextField(labelWithString: "MOVE BREAK")
    private let titleLabel = NSTextField(labelWithString: "该休息了")
    private let messageLabel = NSTextField(wrappingLabelWithString: "")
    private let emojiLabel = NSTextField(labelWithString: "🚶")
    private let timerCaptionLabel = NSTextField(labelWithString: "下次提醒")
    private let timerLabel = NSTextField(labelWithString: "")
    private let footnoteLabel = NSTextField(wrappingLabelWithString: "选择“在忙”只顺延当前这一轮，不会改变你的工作安排。")
    private let contentStack = NSStackView()
    private let statusRow = NSStackView()
    private let copyStack = NSStackView()
    private let timerPillView = NSView()
    private let timerStack = NSStackView()
    private let actionStack = NSStackView()
    private let walkButton = GlassActionButton(title: "我现在去走走", style: .primary)
    private let snoozeButton = GlassActionButton(title: "在忙，稍后提醒我", style: .secondary)
    private var timerPillHeightConstraint: NSLayoutConstraint?
    private var currentAccent = UITheme.success
    private var displayMode: DisplayMode = .reminder
    private weak var cardView: NSView?

    convenience init() {
        let rect = NSRect(origin: .zero, size: Self.windowSize)
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.hasShadow = true
        window.backgroundColor = .clear
        window.level = .statusBar
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        window.isMovableByWindowBackground = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        self.init(window: window)
        buildUI()
    }

    func configure(title: String, message: String, snoozeTitle: String) {
        displayMode = .reminder
        emojiLabel.stringValue = "🚶"
        badgeLabel.stringValue = "健康提醒"
        titleLabel.stringValue = title
        messageLabel.stringValue = message
        timerCaptionLabel.stringValue = "当前节奏"
        timerLabel.stringValue = "起身活动一下"
        walkButton.title = "我现在去走走"
        walkButton.isEnabled = true
        snoozeButton.title = snoozeTitle
        snoozeButton.isEnabled = true
        footnoteLabel.stringValue = "选择“在忙”只顺延当前这一轮，不会改变你的工作安排。"
        applyTimerLayout()
    }

    func configurePreview(title: String, message: String, snoozeTitle: String) {
        displayMode = .preview
        emojiLabel.stringValue = "🚶"
        badgeLabel.stringValue = "提醒预览"
        titleLabel.stringValue = title
        messageLabel.stringValue = message
        timerCaptionLabel.stringValue = "当前节奏"
        timerLabel.stringValue = "仅预览，不计入统计"
        walkButton.title = "关闭预览"
        walkButton.isEnabled = true
        snoozeButton.title = snoozeTitle
        snoozeButton.isEnabled = false
        footnoteLabel.stringValue = "预览不会改变当前计时，也不会写入统计数据。"
        applyTimerLayout()
    }

    func configureBreak(
        remainingSeconds: Int,
        warning: String?,
        skipCount: Int,
        skipNeeded: Int,
        temporaryWorkMinutes: Int,
        canTemporarilyWork: Bool
    ) {
        displayMode = .breaking
        let presentation = BreakWindowPresentation(
            remainingSeconds: remainingSeconds,
            warning: warning != nil,
            skipCount: skipCount,
            skipNeeded: skipNeeded,
            temporaryWorkMinutes: temporaryWorkMinutes,
            canTemporarilyWork: canTemporarilyWork
        )
        emojiLabel.stringValue = presentation.emoji
        badgeLabel.stringValue = presentation.badge
        titleLabel.stringValue = presentation.title
        messageLabel.stringValue = presentation.detail
        timerCaptionLabel.stringValue = presentation.countdownCaption
        timerLabel.stringValue = presentation.countdownText
        walkButton.title = presentation.skipButtonTitle
        walkButton.isEnabled = true
        snoozeButton.title = presentation.temporaryWorkButtonTitle
        snoozeButton.isEnabled = canTemporarilyWork
        footnoteLabel.stringValue = presentation.footnote
        applyTimerLayout()
    }

    func update(status: String) {
        guard displayMode == .reminder else { return }
        timerLabel.stringValue = status
        timerCaptionLabel.stringValue = "当前状态"
        applyTimerLayout()
    }

    func setAccent(waiting: Bool, hint: String) {
        let accent = waiting ? UITheme.warning : UITheme.success
        currentAccent = accent
        badgeLabel.textColor = accent
        walkButton.accentColor = accent
        snoozeButton.accentColor = accent
        applyColors(accent: accent)
    }

    func setBreakAccent(warning: Bool) {
        let accent = warning ? UITheme.warning : NSColor.systemBlue
        currentAccent = accent
        badgeLabel.textColor = accent
        walkButton.accentColor = accent
        snoozeButton.accentColor = accent
        applyColors(accent: accent)
    }

    private weak var topAccent: NSView?

    func show(on screen: NSScreen, style: ReminderStyle) {
        guard let window else { return }
        let wasVisible = window.isVisible
        let frame = ReminderLayout.frame(
            in: screen.visibleFrame,
            windowSize: Self.windowSize,
            style: style
        )
        window.setFrame(frame, display: true)
        applyColors(accent: currentAccent)
        if wasVisible {
            window.alphaValue = 1
            window.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        window.alphaValue = 0
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 1
        }
    }

    func closeReminder() {
        window?.orderOut(nil)
    }

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        let card = NSView(frame: contentView.bounds)
        card.autoresizingMask = [.width, .height]
        card.wantsLayer = true
        card.layer?.cornerRadius = 26
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1
        cardView = card
        contentView.addSubview(card)

        let topAccent = NSView()
        topAccent.wantsLayer = true
        topAccent.translatesAutoresizingMaskIntoConstraints = false
        self.topAccent = topAccent

        emojiLabel.font = NSFont.systemFont(ofSize: 42)
        emojiLabel.alignment = .center
        emojiLabel.translatesAutoresizingMaskIntoConstraints = false

        badgeLabel.font = NSFont.systemFont(ofSize: 12, weight: .bold)
        badgeLabel.textColor = UITheme.success
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = NSFont.systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .labelColor
        titleLabel.alignment = .left
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.font = NSFont.systemFont(ofSize: 14, weight: .regular)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.maximumNumberOfLines = 3
        messageLabel.alignment = .left
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        timerCaptionLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        timerCaptionLabel.textColor = .secondaryLabelColor
        timerCaptionLabel.alignment = .center
        timerCaptionLabel.translatesAutoresizingMaskIntoConstraints = false

        timerLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold)
        timerLabel.textColor = UITheme.success
        timerLabel.alignment = .center
        timerLabel.lineBreakMode = .byTruncatingTail
        timerLabel.translatesAutoresizingMaskIntoConstraints = false

        timerPillView.wantsLayer = true
        timerPillView.layer?.cornerRadius = 18
        timerPillView.layer?.borderWidth = 1
        timerPillView.translatesAutoresizingMaskIntoConstraints = false

        timerStack.orientation = .vertical
        timerStack.alignment = .centerX
        timerStack.distribution = .fill
        timerStack.spacing = 4
        timerStack.translatesAutoresizingMaskIntoConstraints = false
        timerStack.addArrangedSubview(timerCaptionLabel)
        timerStack.addArrangedSubview(timerLabel)

        footnoteLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        footnoteLabel.textColor = .tertiaryLabelColor
        footnoteLabel.alignment = .center
        footnoteLabel.maximumNumberOfLines = 2
        footnoteLabel.translatesAutoresizingMaskIntoConstraints = false

        walkButton.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        walkButton.target = self
        walkButton.action = #selector(handleWalk)
        walkButton.translatesAutoresizingMaskIntoConstraints = false

        snoozeButton.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        snoozeButton.target = self
        snoozeButton.action = #selector(handleSnooze)
        snoozeButton.translatesAutoresizingMaskIntoConstraints = false

        actionStack.orientation = .vertical
        actionStack.alignment = .centerX
        actionStack.distribution = .fill
        actionStack.spacing = 11
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        actionStack.addArrangedSubview(walkButton)
        actionStack.addArrangedSubview(snoozeButton)

        copyStack.orientation = .vertical
        copyStack.alignment = .leading
        copyStack.distribution = .fill
        copyStack.spacing = 6
        copyStack.translatesAutoresizingMaskIntoConstraints = false
        copyStack.addArrangedSubview(badgeLabel)
        copyStack.addArrangedSubview(titleLabel)
        copyStack.addArrangedSubview(messageLabel)

        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.distribution = .fill
        statusRow.spacing = 14
        statusRow.translatesAutoresizingMaskIntoConstraints = false
        statusRow.addArrangedSubview(emojiLabel)
        statusRow.addArrangedSubview(copyStack)

        contentStack.orientation = .vertical
        contentStack.alignment = .centerX
        contentStack.distribution = .fill
        contentStack.spacing = 0
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        contentStack.addArrangedSubview(statusRow)
        contentStack.setCustomSpacing(18, after: statusRow)
        contentStack.addArrangedSubview(timerPillView)
        contentStack.setCustomSpacing(20, after: timerPillView)
        contentStack.addArrangedSubview(actionStack)
        contentStack.setCustomSpacing(12, after: actionStack)
        contentStack.addArrangedSubview(footnoteLabel)

        card.addSubview(topAccent)
        timerPillView.addSubview(timerStack)
        card.addSubview(contentStack)

        let timerHeight = timerPillView.heightAnchor.constraint(equalToConstant: 54)
        timerPillHeightConstraint = timerHeight

        NSLayoutConstraint.activate([
            topAccent.topAnchor.constraint(equalTo: card.topAnchor),
            topAccent.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            topAccent.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            topAccent.heightAnchor.constraint(equalToConstant: 8),

            contentStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            contentStack.centerYAnchor.constraint(equalTo: card.centerYAnchor, constant: 4),
            contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 42),
            contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -42),
            contentStack.topAnchor.constraint(greaterThanOrEqualTo: topAccent.bottomAnchor, constant: 22),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -24),

            statusRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            emojiLabel.widthAnchor.constraint(equalToConstant: 58),
            emojiLabel.heightAnchor.constraint(equalToConstant: 58),
            copyStack.trailingAnchor.constraint(equalTo: statusRow.trailingAnchor),

            messageLabel.widthAnchor.constraint(equalTo: copyStack.widthAnchor),

            timerPillView.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            timerHeight,
            timerStack.centerXAnchor.constraint(equalTo: timerPillView.centerXAnchor),
            timerStack.centerYAnchor.constraint(equalTo: timerPillView.centerYAnchor),
            timerStack.leadingAnchor.constraint(greaterThanOrEqualTo: timerPillView.leadingAnchor, constant: 16),
            timerStack.trailingAnchor.constraint(lessThanOrEqualTo: timerPillView.trailingAnchor, constant: -16),

            actionStack.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            walkButton.widthAnchor.constraint(equalTo: actionStack.widthAnchor),
            snoozeButton.widthAnchor.constraint(equalTo: actionStack.widthAnchor),

            walkButton.heightAnchor.constraint(equalToConstant: 46),
            snoozeButton.heightAnchor.constraint(equalToConstant: 46),
            footnoteLabel.widthAnchor.constraint(equalToConstant: 368)
        ])

        applyColors(accent: currentAccent)
    }

    private func applyTimerLayout() {
        switch displayMode {
        case .reminder, .preview:
            timerLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            timerPillHeightConstraint?.constant = 54
        case .breaking:
            timerLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold)
            timerPillHeightConstraint?.constant = 94
        }
    }

    private func applyColors(accent: NSColor) {
        window?.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        cardView?.layer?.backgroundColor = breakCardBackgroundColor()
        cardView?.layer?.borderColor = breakCardBorderColor()
        topAccent?.layer?.backgroundColor = cgColor(accent, alpha: 0.9)
        timerPillView.layer?.backgroundColor = cgColor(accent, alpha: 0.09)
        timerPillView.layer?.borderColor = cgColor(accent, alpha: 0.24)
        timerLabel.textColor = accent
        timerCaptionLabel.textColor = .secondaryLabelColor
        walkButton.refreshAppearance()
        snoozeButton.refreshAppearance()
    }

    private func cgColor(_ color: NSColor, alpha: CGFloat? = nil) -> CGColor {
        let appearance = window?.contentView?.effectiveAppearance ?? NSApp.effectiveAppearance
        var resolvedColor: CGColor?
        appearance.performAsCurrentDrawingAppearance {
            let adjusted = alpha.map { color.withAlphaComponent($0) } ?? color
            resolvedColor = (adjusted.usingColorSpace(.deviceRGB) ?? adjusted).cgColor
        }
        return resolvedColor ?? (color.usingColorSpace(.deviceRGB) ?? color).cgColor
    }

    private func breakCardBackgroundColor() -> CGColor {
        let appearance = window?.contentView?.effectiveAppearance ?? NSApp.effectiveAppearance
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let color = dark
            ? NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.13, alpha: 0.97)
            : NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.91, alpha: 0.98)
        return cgColor(color)
    }

    private func breakCardBorderColor() -> CGColor {
        let appearance = window?.contentView?.effectiveAppearance ?? NSApp.effectiveAppearance
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let color = dark
            ? NSColor(calibratedWhite: 1, alpha: 0.12)
            : NSColor(calibratedRed: 0.19, green: 0.31, blue: 0.23, alpha: 0.16)
        return cgColor(color)
    }

    @objc private func handleWalk() {
        switch displayMode {
        case .reminder:
            onWalk?()
        case .preview:
            closeReminder()
        case .breaking:
            onSkipBreak?()
        }
    }

    @objc private func handleSnooze() {
        switch displayMode {
        case .reminder:
            onSnooze?()
        case .preview:
            closeReminder()
        case .breaking:
            onTemporaryWork?()
        }
    }
}

private final class GlassActionButton: NSControl {
    enum Style {
        case primary
        case secondary
    }

    var title: String {
        get { titleLabel.stringValue }
        set { titleLabel.stringValue = newValue }
    }

    override var font: NSFont? {
        get { titleLabel.font }
        set { titleLabel.font = newValue ?? NSFont.systemFont(ofSize: 14, weight: .semibold) }
    }

    var accentColor: NSColor = UITheme.success {
        didSet { refreshAppearance() }
    }

    private let style: Style
    private let materialView = NSVisualEffectView()
    private let tintView = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let shineLayer = CAGradientLayer()
    private var isPressed = false {
        didSet { refreshInteractionState() }
    }

    init(title: String, style: Style) {
        self.style = style
        super.init(frame: .zero)
        self.title = title
        buildUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func layout() {
        super.layout()
        shineLayer.frame = bounds
        shineLayer.cornerRadius = 15
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        isPressed = true

        var shouldTrigger = false
        while true {
            guard let nextEvent = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
            let point = convert(nextEvent.locationInWindow, from: nil)
            let isInside = bounds.contains(point)
            isPressed = isInside

            if nextEvent.type == .leftMouseUp {
                shouldTrigger = isInside
                break
            }
        }

        isPressed = false
        if shouldTrigger, let action {
            NSApp.sendAction(action, to: target, from: self)
        }
    }

    private func buildUI() {
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.masksToBounds = false

        materialView.material = .hudWindow
        materialView.blendingMode = .withinWindow
        materialView.state = .active
        materialView.wantsLayer = true
        materialView.layer?.cornerRadius = 15
        materialView.layer?.masksToBounds = true
        materialView.translatesAutoresizingMaskIntoConstraints = false

        tintView.wantsLayer = true
        tintView.layer?.cornerRadius = 15
        tintView.layer?.masksToBounds = true
        tintView.layer?.addSublayer(shineLayer)
        tintView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.alignment = .center
        titleLabel.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(materialView)
        addSubview(tintView)
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            materialView.topAnchor.constraint(equalTo: topAnchor),
            materialView.leadingAnchor.constraint(equalTo: leadingAnchor),
            materialView.trailingAnchor.constraint(equalTo: trailingAnchor),
            materialView.bottomAnchor.constraint(equalTo: bottomAnchor),

            tintView.topAnchor.constraint(equalTo: topAnchor),
            tintView.leadingAnchor.constraint(equalTo: leadingAnchor),
            tintView.trailingAnchor.constraint(equalTo: trailingAnchor),
            tintView.bottomAnchor.constraint(equalTo: bottomAnchor),

            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 18),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -18)
        ])

        refreshAppearance()
    }

    func refreshAppearance() {
        let appearance = effectiveAppearance
        layer?.borderWidth = 1
        layer?.shadowOffset = CGSize(width: 0, height: style == .primary ? -10 : -6)
        layer?.shadowRadius = style == .primary ? 22 : 14
        layer?.shadowOpacity = style == .primary ? 0.2 : 0.08
        layer?.shadowColor = resolvedCGColor(.black, appearance: appearance)

        switch style {
        case .primary:
            titleLabel.textColor = .white
            layer?.borderColor = resolvedCGColor(.white, appearance: appearance, alpha: 0.32)
            tintView.layer?.backgroundColor = resolvedCGColor(accentColor, appearance: appearance, alpha: 0.62)
            materialView.alphaValue = 0.92
            shineLayer.colors = [
                resolvedCGColor(.white, appearance: appearance, alpha: 0.34),
                resolvedCGColor(.white, appearance: appearance, alpha: 0.08),
                resolvedCGColor(.clear, appearance: appearance)
            ]
        case .secondary:
            titleLabel.textColor = .labelColor
            layer?.borderColor = resolvedCGColor(UITheme.panelBorderStrong, appearance: appearance, alpha: 0.9)
            tintView.layer?.backgroundColor = resolvedCGColor(UITheme.panelFillStrong, appearance: appearance, alpha: 0.36)
            materialView.alphaValue = 0.72
            shineLayer.colors = [
                resolvedCGColor(.white, appearance: appearance, alpha: 0.22),
                resolvedCGColor(.white, appearance: appearance, alpha: 0.06),
                resolvedCGColor(.clear, appearance: appearance)
            ]
        }

        shineLayer.startPoint = CGPoint(x: 0.5, y: 1)
        shineLayer.endPoint = CGPoint(x: 0.5, y: 0)
        refreshInteractionState()
    }

    private func refreshInteractionState() {
        alphaValue = isEnabled ? 1 : 0.5
        tintView.alphaValue = isPressed ? 0.78 : 1
        titleLabel.alphaValue = isPressed ? 0.82 : 1
    }
}

private func resolvedCGColor(_ color: NSColor, appearance: NSAppearance, alpha: CGFloat? = nil) -> CGColor {
    var resolvedColor: CGColor?
    appearance.performAsCurrentDrawingAppearance {
        let adjusted = alpha.map { color.withAlphaComponent($0) } ?? color
        resolvedColor = (adjusted.usingColorSpace(.deviceRGB) ?? adjusted).cgColor
    }
    return resolvedColor ?? (color.usingColorSpace(.deviceRGB) ?? color).cgColor
}
