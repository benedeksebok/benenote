// Turns Markdown into HTML. The text is parsed by Foundation; this only writes the tags.
import Foundation

struct MarkdownHTML {
    private typealias Block = PresentationIntent.IntentType

    static func render(_ text: String) -> String {
        var renderer = MarkdownHTML(), body = text[...]
        // The properties at the top of the file (front matter) are not Markdown.
        if text.hasPrefix("---\n"), let end = text.range(of: "\n---\n", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex) {
            let start = text.index(text.startIndex, offsetBy: 4)
            if start < end.lowerBound { renderer.out.append("<pre><code>\(escape(String(text[start..<end.lowerBound])))</code></pre>\n") }
            body = text[end.upperBound...]
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let parsed = try? AttributedString(markdown: String(body), options: options) else { return "<pre>\(escape(text))</pre>" }
        for run in parsed.runs { renderer.add(run, String(parsed[run.range].characters)) }
        renderer.close(to: 0)
        return renderer.out.joined()
    }

    private var out: [String] = []
    /// The blocks around the current text, the outermost first.
    private var open: [Block] = []
    /// The next column in the current table row. Empty cells are missing from the parsed text.
    private var column = 0
    private var heading: (index: Int, text: String) = (0, "")
    private var usedAnchors: [String: Int] = [:]

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private mutating func add(_ run: AttributedString.Runs.Run, _ content: String) {
        let blocks = Array((run.presentationIntent?.components ?? []).reversed())
        var common = 0
        while common < min(open.count, blocks.count), open[common].identity == blocks[common].identity { common += 1 }
        close(to: common)
        for block in blocks[common...] { start(block) }

        let inline = run.inlinePresentationIntent ?? []
        if !inline.isDisjoint(with: [.blockHTML, .inlineHTML]) { out.append(content); return }
        if inline.contains(.lineBreak) { out.append("<br>\n"); return }
        if case .thematicBreak? = blocks.last?.kind { return }

        var text = content
        // A list item that starts with [ ] or [x] is a task.
        if blocks.count >= 2, common <= blocks.count - 2, case .listItem = blocks[blocks.count - 2].kind,
           let mark = ["[ ] ", "[x] ", "[X] "].first(where: text.hasPrefix) {
            out.append("<input type=\"checkbox\" disabled\(mark == "[ ] " ? "" : " checked")> ")
            text.removeFirst(4)
        }
        if case .header? = blocks.last?.kind { heading.text += text }
        var html = Self.escape(text)
        if let image = run.imageURL {
            html = "<img src=\"\(Self.escape(image.relativeString))\" alt=\"\(text == "\u{FFFC}" ? "" : html)\">"
        }
        if inline.contains(.code) { html = "<code>\(html)</code>" }
        if inline.contains(.strikethrough) { html = "<del>\(html)</del>" }
        if inline.contains(.emphasized) { html = "<em>\(html)</em>" }
        if inline.contains(.stronglyEmphasized) { html = "<strong>\(html)</strong>" }
        if let link = run.link { html = "<a href=\"\(Self.escape(link.relativeString))\">\(html)</a>" }
        out.append(html)
    }

    private var columns: [PresentationIntent.TableColumn] {
        for block in open { if case .table(let columns) = block.kind { return columns } }
        return []
    }

    private mutating func start(_ block: Block) {
        open.append(block)
        switch block.kind {
        case .paragraph: out.append("<p>")
        case .header:
            heading = (out.count, "")
            out.append("")
        case .orderedList: out.append("<ol>\n")
        case .unorderedList: out.append("<ul>\n")
        case .listItem(let ordinal):
            if open.count >= 2, case .orderedList = open[open.count - 2].kind { out.append("<li value=\"\(ordinal)\">") } else { out.append("<li>") }
        case .codeBlock: out.append("<pre><code>")
        case .blockQuote: out.append("<blockquote>\n")
        case .thematicBreak: out.append("<hr>\n")
        case .table: out.append("<div class=\"table\"><table>\n")
        case .tableHeaderRow, .tableRow:
            out.append("<tr>")
            column = 0
        case .tableCell(let index):
            fillRow(to: index)
            out.append(cellTag(index))
            column = index + 1
        @unknown default: out.append("<div>")
        }
    }

    private var cell: String {
        open.contains { if case .tableHeaderRow = $0.kind { return true } else { return false } } ? "th" : "td"
    }

    private func cellTag(_ index: Int) -> String {
        var side = "left"
        if columns.indices.contains(index) {
            switch columns[index].alignment {
            case .center: side = "center"
            case .right: side = "right"
            default: break
            }
        }
        return "<\(cell) style=\"text-align: \(side)\">"
    }

    private mutating func fillRow(to index: Int) {
        while column < index { out.append(cellTag(column) + "</\(cell)>"); column += 1 }
    }

    private mutating func close(to count: Int) {
        while open.count > count {
            switch open.last!.kind {
            case .paragraph: out.append("</p>\n")
            case .header(let level):
                out[heading.index] = "<h\(level) id=\"\(Self.escape(anchor(heading.text)))\">"
                out.append("</h\(level)>\n")
            case .orderedList: out.append("</ol>\n")
            case .unorderedList: out.append("</ul>\n")
            case .listItem: out.append("</li>\n")
            case .codeBlock: out.append("</code></pre>\n")
            case .blockQuote: out.append("</blockquote>\n")
            case .thematicBreak: break
            case .table: out.append("</table></div>\n")
            case .tableHeaderRow, .tableRow:
                fillRow(to: columns.count)
                out.append("</tr>\n")
            case .tableCell: out.append("</\(cell)>")
            @unknown default: out.append("</div>\n")
            }
            open.removeLast()
        }
    }

    /// The same names as on GitHub, so that tables of contents work.
    private mutating func anchor(_ title: String) -> String {
        let name = String(title.lowercased().compactMap { $0 == " " ? "-" : $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : nil })
        let count = usedAnchors[name, default: 0]
        usedAnchors[name] = count + 1
        return count == 0 ? name : "\(name)-\(count)"
    }
}
