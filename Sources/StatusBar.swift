// The strip at the bottom: language, size, caret position, line endings and encoding.
import AppKit

final class StatusBar: NSView {
    static let height: CGFloat = 25
    private let stack = NSStackView()
    private var labels: [NSTextField] = []
    var texts: [String] { labels.map(\.stringValue) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // In a narrow window the least important ones disappear first.
        for priority in [Float(300), 100, 500, 200, 400] {
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            labels.append(label)
            stack.addView(label, in: labels.count == 1 ? .leading : .trailing)
            stack.setVisibilityPriority(NSStackView.VisibilityPriority(priority), for: label)
        }
        stack.spacing = 22
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 14)
        stack.setClippingResistancePriority(.defaultLow, for: .horizontal)
        stack.setHuggingPriority(.defaultLow, for: .horizontal)
        stack.frame = NSRect(x: 0, y: 0, width: frame.width, height: Self.height - 1)
        stack.autoresizingMask = [.width]
        stack.translatesAutoresizingMaskIntoConstraints = true
        addSubview(stack)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ doc: Document) {
        let texts = doc.loadError == nil ? doc.statusTexts() : ["", "", "", "", ""]
        for (label, text) in zip(labels, texts) where label.stringValue != text { label.stringValue = text }
    }

    func applyTheme() {
        labels.forEach { $0.textColor = Theme.current.dimText }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.frame.setFill()
        bounds.fill()
        Theme.current.border.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

extension Document {
    func statusTexts() -> [String] {
        let string = textView.textStorage!.string as NSString, selection = textView.selectedRange()
        // Counts what the user sees as one character; for very long pieces the fast, approximate length is enough.
        func count(_ range: NSRange) -> Int {
            range.length > 20_000 ? range.length : string.substring(with: range).count
        }
        let line = lines.line(at: selection.location), start = lines.starts[line]
        var position = "Ln \(line + 1), Col \(count(NSRange(location: start, length: selection.location - start)) + 1)"
        if selection.length > 0 { position += " (\(count(selection)) selected)" }
        let ending = [LineEnding.lf: "Unix (LF)", .crlf: "Windows (CR LF)", .cr: "Macintosh (CR)", .mixed: "Mixed line endings"][format.lineEnding]!
        let encoding: String
        switch format.stringEncoding {
        case .utf8: encoding = "UTF-8"
        case .utf16LittleEndian: encoding = "UTF-16 LE"
        case .utf16BigEndian: encoding = "UTF-16 BE"
        case .windowsCP1250: encoding = "Windows-1250"
        default: encoding = "ISO 8859-1"
        }
        return [highlighter.language?.name ?? "Plain text", "Length \(string.length), Lines \(lines.starts.count)", position,
                ending, encoding + (format.bom ? " BOM" : "")]
    }
}
