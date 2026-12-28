// One tab: a file (or a never saved text) with its own editor view and undo history.
import AppKit

final class EditorTextView: NSTextView {
    weak var document: Document?
    var onDropFiles: (([URL]) -> Void)?
    var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }

    /// A double-click on a web address opens it in the browser. The word is selected as usual.
    override func mouseDown(with event: NSEvent) {
        let link = event.clickCount == 2 && event.modifierFlags.isDisjoint(with: [.shift, .control, .option, .command])
            ? webLink(at: convert(event.locationInWindow, from: nil)) : nil
        // Returns when the button is released.
        super.mouseDown(with: event)
        guard let link else { return }
        // Dragging after the second click selects more words.
        if let end = NSApp.currentEvent, end.type == .leftMouseUp,
           hypot(end.locationInWindow.x - event.locationInWindow.x, end.locationInWindow.y - event.locationInWindow.y) > 4 { return }
        openLink(link)
    }

    private func webLink(at point: NSPoint) -> URL? {
        guard let layout = layoutManager, let container = textContainer, layout.numberOfGlyphs > 0 else { return nil }
        let place = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: place, in: container)
        // Beside the text the nearest character is returned.
        guard layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(place) else { return nil }
        return WebLink.find(in: textStorage!.string as NSString, at: layout.characterIndexForGlyph(at: glyph))
    }

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.fileURL] }

    private func files(_ info: NSDraggingInfo) -> [URL] { droppedFiles(info) }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        files(sender).isEmpty ? super.draggingEntered(sender) : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        files(sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = files(sender)
        if urls.isEmpty { return super.performDragOperation(sender) }
        onDropFiles?(urls)
        return true
    }
}

func droppedFiles(_ info: NSDraggingInfo) -> [URL] {
    info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
}

final class Document: NSObject, NSTextStorageDelegate {
    let id: UUID
    var url: URL?
    var untitledName: String
    var format = TextFormat()
    var stamp: FileStamp?
    /// The text as it is on disk; nil when that is unknown, and the tab then counts as modified.
    private(set) var savedText: NSString? = ""
    private(set) var isModified = false
    var backupIsStale = false
    /// Why the file could not be read. The tab stays, and reading is tried again later.
    var loadError: String?
    /// Selection and scroll position from the last session, applied when the tab is first shown.
    var pendingPosition: (selection: NSRange, top: Int)?

    let undoManager = UndoManager()
    let textView: EditorTextView
    let scrollView = NSScrollView()
    let highlighter: Highlighter
    /// The formatted view, while it is shown instead of the editor.
    var preview: MarkdownPreview?
    private var lineNumbers: LineNumberView!
    private var lineCache: LineIndex?
    var lines: LineIndex {
        if let lineCache { return lineCache }
        let index = LineIndex(textView.textStorage!.string as NSString)
        lineCache = index
        return index
    }

    var title: String { url?.lastPathComponent ?? untitledName }
    var text: String { textView.string }
    var isMarkdown: Bool { loadError == nil && highlighter.language?.style == .markdown }
    var isPristine: Bool { url == nil && !isModified && textView.textStorage!.length == 0 }

    private static let attributes: [NSAttributedString.Key: Any] = {
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let style = NSMutableParagraphStyle()
        style.tabStops = []
        style.defaultTabInterval = 4 * (" " as NSString).size(withAttributes: [.font: font]).width
        return [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: style]
    }()

    init(id: UUID = UUID(), url: URL? = nil, untitledName: String = "") {
        self.id = id
        self.url = url
        self.untitledName = untitledName

        // TextKit 1 with non-contiguous layout opens long files quickly.
        textView = EditorTextView(usingTextLayoutManager: false)
        highlighter = Highlighter(textView)
        super.init()
        textView.document = self
        textView.textStorage!.delegate = self
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.usesFontPanel = false
        // The text must stay exactly what was typed.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        if #available(macOS 14.0, *) { textView.inlinePredictionType = .no }

        // Always a light page, whatever the theme of the frame is.
        textView.appearance = NSAppearance(named: .aqua)
        textView.insertionPointColor = .black
        textView.typingAttributes = Self.attributes
        textView.defaultParagraphStyle = Self.attributes[.paragraphStyle] as? NSParagraphStyle
        textView.textContainerInset = NSSize(width: 4, height: 8)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = .width
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.setAccessibilityLabel("Text")

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.scrollerKnobStyle = .dark
        scrollView.autoresizingMask = [.width, .height]
        lineNumbers = LineNumberView(self)
        scrollView.verticalRulerView = lineNumbers
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        lineNumbers.refresh()
        applyTheme()
        if !Self.wrapsLines { applyWordWrap(); pendingPosition = nil }

        let clip = scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        textView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(viewMoved), name: NSView.boundsDidChangeNotification, object: clip)
        NotificationCenter.default.addObserver(self, selector: #selector(viewMoved), name: NSView.frameDidChangeNotification, object: textView)
    }

    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength: Int) {
        if mask.contains(.editedCharacters) { lineCache = nil }
    }

    /// After scrolling or resizing, other lines are visible.
    @objc private func viewMoved() {
        lineNumbers.needsDisplay = true
        highlighter.colourVisible()
    }

    func applyTheme() {
        textView.backgroundColor = Theme.current.page
        scrollView.backgroundColor = Theme.current.page
        preview?.applyTheme()
        lineNumbers.needsDisplay = true
    }

    /// Whether long lines continue in the next row; the same for every tab.
    static var wrapsLines: Bool {
        get { UserDefaults.standard.object(forKey: "wordWrap") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "wordWrap") }
    }

    /// The caller shows the tab afterwards, which scrolls back to the text that was at the top.
    func applyWordWrap() {
        guard let container = textView.textContainer else { return }
        let wraps = Self.wrapsLines
        if pendingPosition == nil { pendingPosition = (textView.selectedRange(), topCharacter) }
        scrollView.hasHorizontalScroller = !wraps
        textView.isHorizontallyResizable = !wraps
        container.widthTracksTextView = wraps
        let width = scrollView.contentSize.width
        if wraps {
            textView.scroll(NSPoint(x: 0, y: scrollView.contentView.bounds.minY))
            textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
        }
        container.size = NSSize(width: wraps ? width - 2 * textView.textContainerInset.width : .greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.sizeToFit()
        lineNumbers.needsDisplay = true
    }

    func selectionChanged() { lineNumbers.needsDisplay = true }

    /// The language depends on the file name, so this is also needed after Save As.
    func detectLanguage() { highlighter.detect(fileName: url?.lastPathComponent ?? "") }

    private func setText(_ text: String) {
        textView.textStorage!.setAttributedString(NSAttributedString(string: text, attributes: Self.attributes))
        textView.typingAttributes = Self.attributes
        undoManager.removeAllActions()
        detectLanguage()
        lineNumbers.refresh()
    }

    private func currentText() -> NSString { (textView.textStorage!.string as NSString).copy() as! NSString }

    /// Reads the file from disk, replacing the text. Also used when another app changed the file.
    func load() throws {
        guard let url else { return }
        let newStamp = FileStamp(url)
        let (text, format) = TextFile.decode(try Data(contentsOf: url))
        let selection = textView.selectedRange()
        setText(text)
        self.format = format
        stamp = newStamp
        loadError = nil
        let length = textView.textStorage!.length
        textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        markSaved()
    }

    /// Puts back a text that was not saved when the app quit.
    func restore(_ text: String) {
        setText(text)
        if url != nil { savedText = nil }
        isModified = true
    }

    func markSaved() {
        savedText = currentText()
        isModified = false
        backupIsStale = false
    }

    /// The file was deleted by another app: the tab now holds the only copy.
    func markLost() {
        savedText = nil
        isModified = true
        backupIsStale = true
    }

    func textChanged() {
        backupIsStale = true
        lineNumbers.refresh()
        highlighter.textChanged()
        // Undoing back to the saved text makes the tab unmodified again.
        let string = textView.textStorage!.string as NSString
        isModified = savedText.map { $0.length != string.length || !$0.isEqual(to: string as String) } ?? true
    }

    var topCharacter: Int {
        guard let layout = textView.layoutManager, let container = textView.textContainer, layout.numberOfGlyphs > 0 else { return 0 }
        let y = scrollView.contentView.bounds.minY - textView.textContainerOrigin.y
        if y <= 0 { return 0 }
        return layout.characterIndexForGlyph(at: layout.glyphIndex(for: NSPoint(x: 0, y: y), in: container))
    }

    func applyPendingPosition() {
        guard let (selection, top) = pendingPosition else { return }
        pendingPosition = nil
        let length = textView.textStorage!.length
        let start = min(max(selection.location, 0), length)
        textView.setSelectedRange(NSRange(location: start, length: min(max(selection.length, 0), length - start)))
        guard top > 0, top < length, let layout = textView.layoutManager else { return }
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: top + 1))
        let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: top), effectiveRange: nil)
        // The view grows only after layout; make sure the target position exists.
        layout.ensureLayout(for: textView.textContainer!)
        textView.sizeToFit()
        textView.scroll(NSPoint(x: 0, y: line.minY + textView.textContainerOrigin.y))
    }

    func sessionTab() -> SessionTab {
        let selection = pendingPosition?.selection ?? textView.selectedRange()
        return SessionTab(id: id, path: url?.path, untitledName: url == nil ? untitledName : nil, modified: isModified, format: format,
                          stamp: stamp, selectionStart: selection.location, selectionLength: selection.length,
                          topCharacter: pendingPosition?.top ?? topCharacter)
    }
}
