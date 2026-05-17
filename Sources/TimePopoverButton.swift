import Cocoa

final class TimePopoverButton: NSButton {
    var time: TimeOfDay {
        didSet { refreshTitle() }
    }

    var onTimeChanged: ((TimeOfDay) -> Void)?

    private let minuteStep: Int
    private var popover: NSPopover?

    init(time: TimeOfDay, minuteStep: Int = 5) {
        self.time = TimeOfDay(
            hour: time.hour,
            minute: TimePopoverButton.snappedMinute(time.minute, step: minuteStep)
        )
        self.minuteStep = max(minuteStep, 1)
        super.init(frame: .zero)
        configureButton()
    }

    required init?(coder: NSCoder) {
        self.time = TimeOfDay(hour: 9, minute: 0)
        self.minuteStep = 5
        super.init(coder: coder)
        configureButton()
    }

    override var isEnabled: Bool {
        didSet {
            alphaValue = isEnabled ? 1.0 : 0.5
        }
    }

    private func configureButton() {
        bezelStyle = .rounded
        font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        target = self
        action = #selector(showTimePopover)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 88).isActive = true
        refreshTitle()
    }

    private func refreshTitle() {
        title = Self.formatted(time)
    }

    @objc private func showTimePopover() {
        guard isEnabled else { return }
        let controller = TimeWheelPopoverController(time: time, minuteStep: minuteStep)
        controller.onCancel = { [weak self] in
            self?.popover?.close()
        }
        controller.onDone = { [weak self] selectedTime in
            guard let self else { return }
            self.time = selectedTime
            self.onTimeChanged?(selectedTime)
            self.popover?.close()
        }

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 316, height: 292)
        popover.contentViewController = controller
        self.popover = popover
        popover.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
    }

    static func formatted(_ time: TimeOfDay) -> String {
        String(format: "%02d:%02d", time.hour, time.minute)
    }

    private static func snappedMinute(_ minute: Int, step: Int) -> Int {
        let clampedStep = max(step, 1)
        let snapped = Int((Double(minute) / Double(clampedStep)).rounded()) * clampedStep
        return min(max(snapped, 0), 59)
    }
}

private final class TimeWheelPopoverController: NSViewController {
    private enum Layout {
        static let itemHeight: CGFloat = 40
        static let verticalInset: CGFloat = 82
        static let wheelHeight: CGFloat = 206
        static let selectionHeight: CGFloat = 42
    }

    private enum WheelComponent {
        case hour
        case minute
    }

    var onDone: ((TimeOfDay) -> Void)?
    var onCancel: (() -> Void)?

    private let minuteStep: Int
    private let hourScroll = TimeWheelScrollView()
    private let minuteScroll = TimeWheelScrollView()
    private let hourStack = NSStackView()
    private let minuteStack = NSStackView()
    private let selectedLabel = NSTextField(labelWithString: "")
    private var pendingSnapWorkItem: DispatchWorkItem?

    private var selectedHour: Int
    private var selectedMinute: Int

    init(time: TimeOfDay, minuteStep: Int) {
        self.minuteStep = max(minuteStep, 1)
        self.selectedHour = time.hour
        self.selectedMinute = TimeWheelPopoverController.snappedMinute(time.minute, step: minuteStep)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        self.minuteStep = 5
        self.selectedHour = 9
        self.selectedMinute = 0
        super.init(coder: coder)
    }

    override func loadView() {
        view = NSView(frame: NSRect(origin: .zero, size: NSSize(width: 316, height: 292)))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        buildUI()
        refreshSelection()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        scrollToSelectedValues()
    }

    private func buildUI() {
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 10
        header.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        header.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "选择时间")
        title.font = NSFont.systemFont(ofSize: 13, weight: .semibold)

        header.addArrangedSubview(title)

        let separatorTop = separator()
        let wheelArea = NSView()
        wheelArea.translatesAutoresizingMaskIntoConstraints = false

        configureWheelScroll(hourScroll, stack: hourStack)
        configureWheelScroll(minuteScroll, stack: minuteStack)
        hourScroll.onUserScroll = { [weak self] in self?.handleUserScroll(.hour) }
        minuteScroll.onUserScroll = { [weak self] in self?.handleUserScroll(.minute) }

        let selectionBand = NSView()
        selectionBand.wantsLayer = true
        selectionBand.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.11).cgColor
        selectionBand.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.20).cgColor
        selectionBand.layer?.borderWidth = 1
        selectionBand.layer?.cornerRadius = 8
        selectionBand.translatesAutoresizingMaskIntoConstraints = false

        let colon = NSTextField(labelWithString: ":")
        colon.font = NSFont.monospacedDigitSystemFont(ofSize: 24, weight: .bold)
        colon.textColor = .labelColor
        colon.alignment = .center
        colon.translatesAutoresizingMaskIntoConstraints = false

        wheelArea.addSubview(selectionBand)
        wheelArea.addSubview(hourScroll)
        wheelArea.addSubview(colon)
        wheelArea.addSubview(minuteScroll)

        NSLayoutConstraint.activate([
            selectionBand.leadingAnchor.constraint(equalTo: wheelArea.leadingAnchor, constant: 20),
            selectionBand.trailingAnchor.constraint(equalTo: wheelArea.trailingAnchor, constant: -20),
            selectionBand.centerYAnchor.constraint(equalTo: wheelArea.centerYAnchor),
            selectionBand.heightAnchor.constraint(equalToConstant: Layout.selectionHeight),

            hourScroll.leadingAnchor.constraint(equalTo: wheelArea.leadingAnchor, constant: 30),
            hourScroll.topAnchor.constraint(equalTo: wheelArea.topAnchor, constant: 10),
            hourScroll.bottomAnchor.constraint(equalTo: wheelArea.bottomAnchor, constant: -10),
            hourScroll.widthAnchor.constraint(equalToConstant: 96),

            colon.centerXAnchor.constraint(equalTo: wheelArea.centerXAnchor),
            colon.centerYAnchor.constraint(equalTo: wheelArea.centerYAnchor),
            colon.widthAnchor.constraint(equalToConstant: 28),

            minuteScroll.trailingAnchor.constraint(equalTo: wheelArea.trailingAnchor, constant: -30),
            minuteScroll.topAnchor.constraint(equalTo: wheelArea.topAnchor, constant: 10),
            minuteScroll.bottomAnchor.constraint(equalTo: wheelArea.bottomAnchor, constant: -10),
            minuteScroll.widthAnchor.constraint(equalToConstant: 96)
        ])

        addHourItems()
        addMinuteItems()

        let separatorBottom = separator()
        let footer = NSStackView()
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 10
        footer.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        footer.translatesAutoresizingMaskIntoConstraints = false

        selectedLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        selectedLabel.textColor = .secondaryLabelColor

        let footerSpacer = NSView()
        footerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let cancel = NSButton(title: "取消", target: self, action: #selector(cancel))
        cancel.bezelStyle = .rounded

        let done = NSButton(title: "完成", target: self, action: #selector(done))
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"

        footer.addArrangedSubview(selectedLabel)
        footer.addArrangedSubview(footerSpacer)
        footer.addArrangedSubview(cancel)
        footer.addArrangedSubview(done)

        root.addArrangedSubview(header)
        root.addArrangedSubview(separatorTop)
        root.addArrangedSubview(wheelArea)
        root.addArrangedSubview(separatorBottom)
        root.addArrangedSubview(footer)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            wheelArea.heightAnchor.constraint(equalToConstant: Layout.wheelHeight),
            separatorTop.heightAnchor.constraint(equalToConstant: 1),
            separatorBottom.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    private func configureWheelScroll(_ scroll: NSScrollView, stack: NSStackView) {
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false

        let document = NSView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: Layout.verticalInset),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -Layout.verticalInset),
            stack.widthAnchor.constraint(equalTo: document.widthAnchor)
        ])

        scroll.documentView = document
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        scroll.allowsMagnification = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        document.widthAnchor.constraint(equalTo: scroll.widthAnchor).isActive = true
    }

    private func addHourItems() {
        for hour in 0...23 {
            hourStack.addArrangedSubview(
                itemButton(
                    title: String(format: "%02d", hour),
                    tag: hour,
                    action: #selector(selectHour(_:)),
                    scrollView: hourScroll
                )
            )
        }
    }

    private func addMinuteItems() {
        var minute = 0
        while minute < 60 {
            minuteStack.addArrangedSubview(
                itemButton(
                    title: String(format: "%02d", minute),
                    tag: minute,
                    action: #selector(selectMinute(_:)),
                    scrollView: minuteScroll
                )
            )
            minute += minuteStep
        }
    }

    private func itemButton(title: String, tag: Int, action: Selector, scrollView: TimeWheelScrollView) -> NSButton {
        let button = TimeWheelItemButton(title: title, target: self, action: action)
        button.tag = tag
        button.wheelScrollView = scrollView
        button.isBordered = false
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
        button.alignment = .center
        button.contentTintColor = .secondaryLabelColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: Layout.itemHeight).isActive = true
        button.widthAnchor.constraint(equalToConstant: 86).isActive = true
        return button
    }

    private func separator() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.separatorColor.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    @objc private func selectHour(_ sender: NSButton) {
        selectedHour = sender.tag
        refreshSelection()
        scrollToSelectedValues()
    }

    @objc private func selectMinute(_ sender: NSButton) {
        selectedMinute = sender.tag
        refreshSelection()
        scrollToSelectedValues()
    }

    @objc private func done() {
        onDone?(TimeOfDay(hour: selectedHour, minute: selectedMinute))
    }

    @objc private func cancel() {
        onCancel?()
    }

    private func refreshSelection() {
        refreshButtons(in: hourStack, selectedTag: selectedHour)
        refreshButtons(in: minuteStack, selectedTag: selectedMinute)
        selectedLabel.stringValue = "当前选择 \(TimePopoverButton.formatted(TimeOfDay(hour: selectedHour, minute: selectedMinute)))"
    }

    private func refreshButtons(in stack: NSStackView, selectedTag: Int) {
        let buttons = stack.arrangedSubviews.compactMap { $0 as? NSButton }
        let tags = buttons.map(\.tag)
        let styles = TimeWheelSelectionStyle.styles(for: tags, selectedTag: selectedTag)

        for button in buttons {
            guard let style = styles[button.tag] else { continue }
            button.font = NSFont.monospacedDigitSystemFont(ofSize: style.fontSize, weight: style.fontWeight)
            button.contentTintColor = style.textColor
            button.alphaValue = style.alpha
        }
    }

    private func scrollToSelectedValues() {
        scroll(hourScroll, toTag: selectedHour)
        scroll(minuteScroll, toTag: selectedMinute)
    }

    private func handleUserScroll(_ component: WheelComponent) {
        switch component {
        case .hour:
            if let centeredHour = centeredTag(in: hourScroll), centeredHour != selectedHour {
                selectedHour = centeredHour
                refreshSelection()
            }
        case .minute:
            if let centeredMinute = centeredTag(in: minuteScroll), centeredMinute != selectedMinute {
                selectedMinute = centeredMinute
                refreshSelection()
            }
        }

        scheduleSnapToSelectedValues()
    }

    private func centeredTag(in scroll: NSScrollView) -> Int? {
        scroll.documentView?.layoutSubtreeIfNeeded()
        guard let document = scroll.documentView,
              let stack = document.subviews.first as? NSStackView else { return nil }

        stack.layoutSubtreeIfNeeded()
        let visibleMidY = scroll.contentView.bounds.midY
        return stack.arrangedSubviews
            .compactMap { $0 as? NSButton }
            .min { lhs, rhs in
                abs(centerY(of: lhs, in: document) - visibleMidY) < abs(centerY(of: rhs, in: document) - visibleMidY)
            }?
            .tag
    }

    private func centerY(of button: NSButton, in document: NSView) -> CGFloat {
        button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: document).y
    }

    private func scheduleSnapToSelectedValues() {
        pendingSnapWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.scrollToSelectedValues()
        }
        pendingSnapWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: workItem)
    }

    private func scroll(_ scroll: NSScrollView, toTag tag: Int) {
        scroll.documentView?.layoutSubtreeIfNeeded()
        guard let document = scroll.documentView,
              let stack = (document.subviews.first as? NSStackView),
              let button = stack.arrangedSubviews.compactMap({ $0 as? NSButton }).first(where: { $0.tag == tag }) else { return }
        stack.layoutSubtreeIfNeeded()
        let itemCenterY = centerY(of: button, in: document)
        let maxOriginY = max(document.bounds.height - scroll.contentView.bounds.height, 0)
        let targetY = TimeWheelScrollPosition.targetOriginY(
            itemCenterY: itemCenterY,
            visibleHeight: scroll.contentView.bounds.height,
            maxOriginY: maxOriginY
        )
        scroll.contentView.scroll(to: NSPoint(x: 0, y: targetY))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private static func snappedMinute(_ minute: Int, step: Int) -> Int {
        let clampedStep = max(step, 1)
        let snapped = Int((Double(minute) / Double(clampedStep)).rounded()) * clampedStep
        return min(max(snapped, 0), 59)
    }
}

enum TimeWheelScrollPosition {
    static func targetOriginY(itemCenterY: CGFloat, visibleHeight: CGFloat, maxOriginY: CGFloat) -> CGFloat {
        min(max(itemCenterY - visibleHeight / 2, 0), max(maxOriginY, 0))
    }
}

enum TimeWheelDragPosition {
    static func nextOriginY(
        currentOriginY: CGFloat,
        dragDeltaY: CGFloat,
        maxOriginY: CGFloat,
        usesNaturalScrollDirection: Bool
    ) -> CGFloat {
        let adjustedDeltaY = usesNaturalScrollDirection ? dragDeltaY : -dragDeltaY
        return min(max(currentOriginY - adjustedDeltaY, 0), max(maxOriginY, 0))
    }
}

private final class TimeWheelScrollView: NSScrollView {
    var onUserScroll: (() -> Void)?
    private var dragStartLocation: NSPoint?
    private var dragStartOriginY: CGFloat = 0
    private var didDrag = false

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        onUserScroll?()
    }

    override func mouseDown(with event: NSEvent) {
        beginDrag(at: event.locationInWindow)
        trackDragEvents()
        _ = finishDrag()
    }

    func beginDrag(at windowLocation: NSPoint) {
        dragStartLocation = convert(windowLocation, from: nil)
        dragStartOriginY = contentView.bounds.origin.y
        didDrag = false
    }

    func updateDrag(to windowLocation: NSPoint) {
        guard let dragStartLocation, let document = documentView else {
            return
        }

        let currentLocation = convert(windowLocation, from: nil)
        let deltaY = currentLocation.y - dragStartLocation.y
        guard abs(deltaY) >= 2 else { return }

        didDrag = true
        let maxOriginY = max(document.bounds.height - contentView.bounds.height, 0)
        let nextY = TimeWheelDragPosition.nextOriginY(
            currentOriginY: dragStartOriginY,
            dragDeltaY: deltaY,
            maxOriginY: maxOriginY,
            usesNaturalScrollDirection: TimeWheelScrollSettings.usesNaturalScrollDirection
        )
        contentView.scroll(to: NSPoint(x: 0, y: nextY))
        reflectScrolledClipView(contentView)
        onUserScroll?()
    }

    @discardableResult
    func finishDrag() -> Bool {
        defer {
            dragStartLocation = nil
            didDrag = false
        }

        if didDrag {
            onUserScroll?()
            return true
        }

        return false
    }

    private func trackDragEvents() {
        while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            switch event.type {
            case .leftMouseDragged:
                updateDrag(to: event.locationInWindow)
            case .leftMouseUp:
                return
            default:
                break
            }
        }
    }
}

private final class TimeWheelItemButton: NSButton {
    weak var wheelScrollView: TimeWheelScrollView?

    override func mouseDown(with event: NSEvent) {
        guard let wheelScrollView else {
            super.mouseDown(with: event)
            return
        }

        wheelScrollView.beginDrag(at: event.locationInWindow)
        while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            switch event.type {
            case .leftMouseDragged:
                wheelScrollView.updateDrag(to: event.locationInWindow)
            case .leftMouseUp:
                let didDrag = wheelScrollView.finishDrag()
                if !didDrag, let action {
                    NSApp.sendAction(action, to: target, from: self)
                }
                return
            default:
                break
            }
        }

        _ = wheelScrollView.finishDrag()
    }
}

enum TimeWheelScrollSettings {
    static var usesNaturalScrollDirection: Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "com.apple.swipescrolldirection") != nil {
            return defaults.bool(forKey: "com.apple.swipescrolldirection")
        }
        return true
    }
}

struct TimeWheelSelectionItemStyle: Equatable {
    let isSelected: Bool
    let fontSize: CGFloat
    let fontWeight: NSFont.Weight
    let textColor: NSColor
    let alpha: CGFloat
}

enum TimeWheelSelectionStyle {
    static func styles(for tags: [Int], selectedTag: Int) -> [Int: TimeWheelSelectionItemStyle] {
        guard let selectedIndex = tags.firstIndex(of: selectedTag) else { return [:] }

        return Dictionary(uniqueKeysWithValues: tags.enumerated().map { index, tag in
            let distance = abs(index - selectedIndex)
            let style: TimeWheelSelectionItemStyle

            if distance == 0 {
                style = TimeWheelSelectionItemStyle(
                    isSelected: true,
                    fontSize: 22,
                    fontWeight: .bold,
                    textColor: .labelColor,
                    alpha: 1.0
                )
            } else if distance == 1 {
                style = TimeWheelSelectionItemStyle(
                    isSelected: false,
                    fontSize: 18,
                    fontWeight: .semibold,
                    textColor: .secondaryLabelColor,
                    alpha: 0.64
                )
            } else {
                style = TimeWheelSelectionItemStyle(
                    isSelected: false,
                    fontSize: 17,
                    fontWeight: .regular,
                    textColor: .tertiaryLabelColor,
                    alpha: 0.32
                )
            }

            return (tag, style)
        })
    }
}
