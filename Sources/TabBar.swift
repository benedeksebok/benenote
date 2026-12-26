// The row of tabs, with the buttons for the Markdown preview, a new tab and the theme.
import AppKit

struct TabInfo {
    var title: String
    var tooltip: String
    var modified: Bool
    var unavailable: Bool
}

private func symbolButton(_ symbol: String, _ label: String, _ size: CGFloat) -> NSButton {
    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)!
        .withSymbolConfiguration(.init(pointSize: size, weight: .medium))!
    let button = NSButton(image: image, target: nil, action: nil)
    button.isBordered = false
    button.toolTip = label
    button.setAccessibilityLabel(label)
    return button
}

/// The x on a tab. A round background grows and fades in behind it under the mouse, and gets darker while pressed.
final class CloseButton: NSButton {
    let highlight = CALayer()
    var normalTint = NSColor.gray { didSet { updateTint() } }
    private(set) var isHovered = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        imagePosition = .imageOnly
        toolTip = "Close Tab"
        setAccessibilityLabel("Close Tab")
        wantsLayer = true
        highlight.opacity = 0
        highlight.transform = CATransform3DMakeScale(0.5, 0.5, 1)
        layer?.addSublayer(highlight)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isHidden: Bool { didSet { if isHidden { setHovered(false) } } }
    override var isHighlighted: Bool { didSet { animate() } }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.bounds = CGRect(origin: .zero, size: bounds.size)
        highlight.position = CGPoint(x: bounds.midX, y: bounds.midY)
        highlight.cornerRadius = bounds.height / 2
        CATransaction.commit()
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    func setHovered(_ hovered: Bool) {
        guard hovered != isHovered else { return }
        isHovered = hovered
        updateTint()
        animate()
    }

    private func updateTint() { contentTintColor = isHovered ? Theme.current.text : normalTint }

    private func animate() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.15)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        highlight.backgroundColor = Theme.current.text.cgColor
        highlight.opacity = !isHovered ? 0 : isHighlighted ? 0.3 : 0.16
        highlight.transform = isHovered ? CATransform3DIdentity : CATransform3DMakeScale(0.5, 0.5, 1)
        CATransaction.commit()
    }
}

final class TabView: NSView {
    weak var bar: TabBar?
    var index = 0
    var info = TabInfo(title: "", tooltip: "", modified: false, unavailable: false)
    var isSelected = false
    /// The next tab is the selected one: no separator between them.
    var isBeforeSelected = false
    private var hovered = false
    let closeButton = CloseButton(frame: .zero)
    private static let font = NSFont.systemFont(ofSize: 12)

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(closeButton)
        closeButton.target = self
        closeButton.action = #selector(close)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
    }

    required init?(coder: NSCoder) { fatalError() }

    var preferredWidth: CGFloat {
        min(max((info.title as NSString).size(withAttributes: [.font: Self.font]).width.rounded(.up) + 46, 90), 240)
    }

    func refresh() {
        let theme = Theme.current
        let showsDot = info.modified && !hovered
        closeButton.image = NSImage(systemSymbolName: showsDot ? "circle.fill" : "xmark", accessibilityDescription: "Close Tab")!
            .withSymbolConfiguration(.init(pointSize: 9, weight: .medium))
        closeButton.normalTint = showsDot ? theme.accent : theme.dimText
        closeButton.isHidden = !(info.modified || isSelected || hovered)
        toolTip = info.tooltip
        setAccessibilityLabel(info.title + (info.modified ? ", modified" : ""))
        setAccessibilityValue(isSelected ? 1 : 0)
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        closeButton.frame = NSRect(x: bounds.width - 26, y: (bounds.height - 18) / 2, width: 18, height: 18)
    }

    /// Rounded at the top only: the lower corners are below the visible part.
    private func shape(_ r: NSRect) -> NSBezierPath {
        let radius: CGFloat = 4
        return NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.minY - radius, width: r.width, height: r.height + radius), xRadius: radius, yRadius: radius)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        if isSelected || hovered {
            NSGraphicsContext.saveGraphicsState()
            shape(bounds).addClip()
            (isSelected ? theme.activeTab : theme.hoverTab).setFill()
            bounds.fill()
            if isSelected {
                theme.accent.setFill()
                NSRect(x: 0, y: bounds.height - 2.5, width: bounds.width, height: 2.5).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        if !isSelected && !isBeforeSelected {
            theme.border.setFill()
            NSRect(x: bounds.width - 1, y: 8, width: 1, height: bounds.height - 16).fill()
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingMiddle
        var attributes: [NSAttributedString.Key: Any] = [
            .font: Self.font, .foregroundColor: isSelected ? theme.text : theme.dimText, .paragraphStyle: style,
        ]
        if info.unavailable { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        let height = (info.title as NSString).size(withAttributes: attributes).height
        (info.title as NSString).draw(in: NSRect(x: 12, y: ((bounds.height - height) / 2).rounded(), width: bounds.width - 40, height: height),
                                      withAttributes: attributes)
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; refresh() }
    override func mouseExited(with event: NSEvent) { hovered = false; refresh() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { bar?.trackMouse(from: self, event) }
    override func otherMouseUp(with event: NSEvent) { if event.buttonNumber == 2 { close() } }
    override func menu(for event: NSEvent) -> NSMenu? { bar?.menuForTab?(index) }
    override func accessibilityPerformPress() -> Bool { bar?.onSelect?(index); return true }
    @objc private func close() { bar?.onClose?(index) }
}

final class TabBar: NSView {
    static let height: CGFloat = 34
    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var onNew: (() -> Void)?
    var onToggleTheme: (() -> Void)?
    var onTogglePreview: (() -> Void)?
    var onDropFiles: (([URL]) -> Void)?
    var menuForTab: ((Int) -> NSMenu?)?

    private let clip = NSView()
    private(set) var tabs: [TabView] = []
    /// Only visible for Markdown files.
    let previewButton = symbolButton("eye", "Show Preview", 13)
    private let newButton = symbolButton("plus", "New Tab", 13)
    private let themeButton = symbolButton("moon", "Switch Theme", 13)
    private var offset: CGFloat = 0
    private var selected = 0
    /// The tab that follows the mouse.
    private var dragged: TabView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clip.clipsToBounds = true
        clip.setAccessibilityElement(true)
        clip.setAccessibilityRole(.tabGroup)
        [clip, previewButton, newButton, themeButton].forEach(addSubview)
        previewButton.isHidden = true
        previewButton.target = self
        previewButton.action = #selector(togglePreview)
        newButton.target = self
        newButton.action = #selector(newTab)
        themeButton.target = self
        themeButton.action = #selector(toggleTheme)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func newTab() { onNew?() }
    @objc private func toggleTheme() { onToggleTheme?() }
    @objc private func togglePreview() { onTogglePreview?() }

    /// Call before update, which makes room for the button.
    func updatePreviewButton(visible: Bool, active: Bool) {
        let label = active ? "Back to Editing" : "Show Preview"
        previewButton.isHidden = !visible
        previewButton.image = NSImage(systemSymbolName: active ? "pencil" : "eye", accessibilityDescription: label)!
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        previewButton.toolTip = label
        previewButton.setAccessibilityLabel(label)
    }

    func update(_ infos: [TabInfo], selected: Int) {
        while tabs.count > infos.count { tabs.removeLast().removeFromSuperview() }
        while tabs.count < infos.count {
            let tab = TabView()
            tab.bar = self
            tabs.append(tab)
            clip.addSubview(tab)
        }
        self.selected = selected
        for (i, info) in infos.enumerated() {
            tabs[i].index = i
            tabs[i].info = info
            tabs[i].isSelected = i == selected
            tabs[i].isBeforeSelected = i + 1 == selected
            tabs[i].refresh()
        }
        arrange(reveal: true, animated: dragged != nil)
    }

    func applyTheme() {
        let theme = Theme.current
        let label = theme.dark ? "Switch to Light Theme" : "Switch to Dark Theme"
        themeButton.image = NSImage(systemSymbolName: theme.dark ? "sun.max" : "moon", accessibilityDescription: label)!
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        themeButton.toolTip = label
        themeButton.setAccessibilityLabel(label)
        [previewButton, newButton, themeButton].forEach { $0.contentTintColor = theme.dimText }
        tabs.forEach { $0.refresh() }
        needsDisplay = true
    }

    /// Where each tab belongs.
    private func slots() -> [(x: CGFloat, width: CGFloat)] {
        var x = -offset
        return tabs.map { tab in
            defer { x += tab.preferredWidth }
            return (x, tab.preferredWidth)
        }
    }

    private func place(_ tab: TabView, x: CGFloat, width: CGFloat, animated: Bool) {
        let frame = NSRect(x: x, y: 0, width: width, height: clip.bounds.height)
        NSAnimationContext.runAnimationGroup { context in
            // Zero also stops an animation that is still running.
            context.duration = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.18 : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            tab.animator().frame = frame
        }
        if !animated { tab.frame = frame }
    }

    private func arrange(reveal: Bool, animated: Bool = false) {
        clip.frame = NSRect(x: 0, y: 1, width: max(bounds.width - (previewButton.isHidden ? 72 : 102), 0), height: bounds.height - 1)
        previewButton.frame = NSRect(x: bounds.width - 96, y: (bounds.height - 26) / 2, width: 28, height: 26)
        newButton.frame = NSRect(x: bounds.width - 66, y: (bounds.height - 26) / 2, width: 28, height: 26)
        themeButton.frame = NSRect(x: bounds.width - 36, y: (bounds.height - 26) / 2, width: 28, height: 26)
        let widths = tabs.map(\.preferredWidth)
        let total = widths.reduce(0, +)
        if reveal, tabs.indices.contains(selected) {
            let start = widths[..<selected].reduce(0, +)
            offset = min(max(offset, start + widths[selected] - clip.bounds.width), start)
        }
        offset = max(min(offset, total - clip.bounds.width), 0)
        for (tab, slot) in zip(tabs, slots()) where tab !== dragged {
            place(tab, x: slot.x, width: slot.width, animated: animated)
        }
    }

    override func layout() {
        super.layout()
        arrange(reveal: false)
    }

    override func scrollWheel(with event: NSEvent) {
        let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
        offset -= event.hasPreciseScrollingDeltas ? delta : delta * 20
        arrange(reveal: false)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.frame.setFill()
        bounds.fill()
        theme.border.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    /// Selects the tab, then lets it follow the mouse while the others slide out of its way.
    fileprivate func trackMouse(from tab: TabView, _ event: NSEvent) {
        let start = event.locationInWindow.x
        onSelect?(tab.index)
        let grab = clip.convert(event.locationInWindow, from: nil).x - tab.frame.minX
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), next.type != .leftMouseUp {
            if dragged == nil {
                guard abs(next.locationInWindow.x - start) > 6 else { continue }
                dragged = tab
                tab.layer?.zPosition = 1
            }
            let x = clip.convert(next.locationInWindow, from: nil).x - grab
            place(tab, x: min(max(x, 0), max(clip.bounds.width - tab.frame.width, 0)), width: tab.frame.width, animated: false)
            // Compared with where the neighbours belong, not with where their animation is just now.
            while let from = tabs.firstIndex(of: tab) {
                let slots = self.slots()
                if from > 0, tab.frame.minX < slots[from - 1].x + slots[from - 1].width / 2 { reorder(from, from - 1) }
                else if from < tabs.count - 1, tab.frame.maxX > slots[from + 1].x + slots[from + 1].width / 2 { reorder(from, from + 1) }
                else { break }
            }
        }
        guard dragged != nil else { return }
        dragged = nil
        tab.layer?.zPosition = 0
        arrange(reveal: true, animated: true)
    }

    private func reorder(_ from: Int, _ to: Int) {
        // The views move with their tabs, so that they can slide to the new places.
        tabs.insert(tabs.remove(at: from), at: to)
        onMove?(from, to)
    }

    // Double-click on the empty part opens a new tab, like in Notepad++.
    override func mouseDown(with event: NSEvent) { if event.clickCount == 2 { onNew?() } }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { droppedFiles(sender).isEmpty ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDropFiles?(droppedFiles(sender))
        return true
    }
}
