// Colours the visible part of one editor: the code and the web addresses. The colours are display-only: they never get into the text, the clipboard or undo.
import AppKit

final class Highlighter {
    private unowned let textView: NSTextView
    private(set) var language: Language?
    private(set) var tokens: [Token] = []
    private var applied: NSRange?
    private var timer: Timer?
    private var isStale = false

    /// Longer texts are coloured only when typing pauses; very long ones not at all.
    private static let instantLimit = 200_000, limit = 5_000_000

    /// Whether web addresses are coloured and underlined; the same for every tab.
    static var showsLinks: Bool {
        get { UserDefaults.standard.object(forKey: "highlightLinks") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "highlightLinks") }
    }

    init(_ textView: NSTextView) { self.textView = textView }

    deinit { timer?.invalidate() }

    private var string: NSString { textView.textStorage!.string as NSString }

    func detect(fileName: String) {
        language = Language.detect(fileName: fileName, text: string)
        update()
    }

    func textChanged() {
        timer?.invalidate()
        timer = nil
        guard language != nil, string.length > Self.instantLimit else { update(); return }
        // Until then the colours already shown move along with the text.
        isStale = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in self?.update() }
    }

    private func update() {
        timer?.invalidate()
        timer = nil
        isStale = false
        applied = nil
        if let language, string.length <= Self.limit { tokens = Lexer.tokens(string, language) } else { tokens = [] }
        colourVisible()
    }

    func linksToggled() {
        applied = nil
        colourVisible()
    }

    func colourVisible() {
        guard !isStale, let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let length = string.length
        let glyphs = layout.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        if let applied, applied.location <= visible.location, NSMaxRange(applied) >= NSMaxRange(visible) { return }
        let start = max(visible.location - 3000, 0), end = min(NSMaxRange(visible) + 3000, length)
        let range = NSRange(location: start, length: max(end - start, 0))
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        layout.removeTemporaryAttribute(.underlineStyle, forCharacterRange: range)
        // Tokens are in order and do not overlap: find the first one that reaches into the range.
        var low = 0, high = tokens.count
        while low < high {
            let middle = (low + high) / 2
            if tokens[middle].range.upperBound <= start { low = middle + 1 } else { high = middle }
        }
        while low < tokens.count, tokens[low].range.lowerBound < end {
            let r = tokens[low].range.clamped(to: start..<end)
            layout.addTemporaryAttribute(.foregroundColor, value: Theme.colour(tokens[low].kind), forCharacterRange: NSRange(r))
            low += 1
        }
        // Without word wrap a huge line counts as visible as a whole; looking through it at every key would be slow.
        if Self.showsLinks, range.length <= Self.instantLimit {
            for link in WebLink.all(in: string, touching: range) {
                layout.addTemporaryAttributes([.foregroundColor: Theme.link, .underlineStyle: NSUnderlineStyle.single.rawValue],
                                              forCharacterRange: NSIntersectionRange(link.range, range))
            }
        }
        applied = range
    }
}
