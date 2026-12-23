// Line numbers beside the text. They belong to the page, so they have its background.
import AppKit

final class LineNumberView: NSRulerView {
    private unowned let document: Document
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

    init(_ document: Document) {
        self.document = document
        super.init(scrollView: document.scrollView, orientation: .verticalRuler)
        clientView = document.textView
        clipsToBounds = true
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        ruleThickness = 40
        setAccessibilityElement(false)
    }

    required init(coder: NSCoder) { fatalError() }

    func refresh() {
        let digits = max(String(document.lines.starts.count).count, 3)
        let width = (CGFloat(digits) * ("8" as NSString).size(withAttributes: [.font: Self.font]).width + 18).rounded(.up)
        if ruleThickness != width { ruleThickness = width }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.page.setFill()
        bounds.fill()
        NSColor(white: 0, alpha: 0.12).setFill()
        NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()

        let view = document.textView
        guard let layout = view.layoutManager, let container = view.textContainer else { return }
        let lines = document.lines, length = view.textStorage!.length
        let offset = convert(NSPoint.zero, from: view).y + view.textContainerOrigin.y
        let current = lines.line(at: view.selectedRange().location)

        func number(_ line: Int, _ rect: NSRect) {
            let text = String(line + 1) as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor(white: line == current ? 0.1 : 0.42, alpha: 1)]
            let size = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: bounds.width - size.width - 9, y: rect.minY + offset + (rect.height - size.height) / 2), withAttributes: attributes)
        }

        // The whole width, because without word wrap the short lines can be scrolled out to the left.
        let area = NSRect(x: 0, y: view.visibleRect.minY, width: view.bounds.width, height: view.visibleRect.height)
        let glyphs = layout.glyphRange(forBoundingRect: area, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var line = lines.line(at: visible.location)
        while line < lines.starts.count, lines.starts[line] < length, lines.starts[line] <= NSMaxRange(visible) {
            // A wrapped line has its number at its first row only.
            number(line, layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: lines.starts[line]), effectiveRange: nil))
            line += 1
        }
        // The empty last line has no character of its own.
        if NSMaxRange(visible) >= length, lines.starts.last == length {
            var rect = layout.extraLineFragmentRect
            if rect.height == 0 { rect.size.height = layout.defaultLineHeight(for: view.font ?? Self.font) }
            number(lines.starts.count - 1, rect)
        }
    }
}
