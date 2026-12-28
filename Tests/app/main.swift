// Drives the real window in this process, with a temporary session folder.
// Usage: tests <work folder>   Screenshots of both themes are written to the work folder.
import AppKit

_ = NSApplication.shared
UserDefaults.standard.set("light", forKey: "theme")
UserDefaults.standard.removeObject(forKey: "wordWrap")
UserDefaults.standard.removeObject(forKey: "highlightLinks")

// Encodings and line endings survive opening and saving.
let samples: [(String, [UInt8])] = [
    ("empty", []), ("UTF-8", Array("árvíztűrő 🙂\nb".utf8)), ("UTF-8 BOM", [0xEF, 0xBB, 0xBF] + Array("á\r\nb\r\n".utf8)),
    ("UTF-16 LE", [0xFF, 0xFE, 0x61, 0, 0x0D, 0, 0x0A, 0]), ("UTF-16 BE", [0xFE, 0xFF, 0, 0x61, 0, 0x0A]),
    ("Windows-1250", [0xE1, 0xF5, 0xFB, 0x0D, 0x0A]), ("CR", Array("a\rb\r".utf8)), ("mixed", Array("a\r\nb\nc\rd".utf8)),
    ("binary", Array(0...255)), ("odd UTF-16", [0xFF, 0xFE, 0x61]), ("decomposed", Array("a\u{301}".utf8)),
]
for (name, bytes) in samples {
    let (text, format) = TextFile.decode(Data(bytes))
    check(TextFile.encode(text, format) == Data(bytes), "round trip: \(name)")
}
check(TextFile.decode(Data([0xF5, 0xFB])).text == "őű", "Windows-1250 is recognised")
check(TextFile.encode("🙂", TextFormat(encoding: String.Encoding.windowsCP1250.rawValue)) == nil, "unstorable characters are noticed")

func type(_ c: MainWindowController, _ text: String) {
    let view = c.current.textView
    view.insertText(text, replacementRange: NSRange(location: view.textStorage!.length, length: 0))
}
let a = write("a.txt", "first file\r\nsecond line\r\n"), b = write("b.md", "# Title\n"), gone = write("gone.txt", "gone")
let long = write("long.txt", (1...3000).map { "line \($0)\n" }.joined())

var c = start()
check(c.documents.map(\.title) == ["new 1"], "starts with an empty tab")
c.open([a, b, gone, long])
check(c.documents.map(\.title) == ["a.txt", "b.md", "gone.txt", "long.txt"], "files open in tabs, replacing the empty one")
c.open([b])
check(c.documents.count == 4 && c.selected == 1, "an open file is only selected")
c.select(0)
type(c, "unsaved ő")
check(c.current.isModified && !c.documents[1].isModified, "typing marks only that tab")
c.current.undoManager.undo()
check(!c.current.isModified, "undo back to the saved text clears the mark")
c.current.undoManager.redo()
c.newTab(nil)
type(c, "never saved")
c.select(3)
spin()
let longView = c.current.textView
longView.setSelectedRange(NSRange(location: 15000, length: 4))
longView.scrollRangeToVisible(longView.selectedRange())
let top = c.current.topCharacter
check(top > 1000, "long file is scrolled")
c.select(0)

// No explicit save here: the timer has to write the session, as before a crash.
spin(1.4)
try! fm.removeItem(at: gone)
c = start()
check(c.documents.map(\.title) == ["a.txt", "b.md", "gone.txt", "long.txt", "new 1"] && c.selected == 0, "tabs come back in order")
check(c.current.text == "first file\nsecond line\nunsaved ő" && c.current.isModified, "modified text comes back")
check(read(a) == "first file\r\nsecond line\r\n", "the file itself is untouched")
check(c.documents[4].text == "never saved" && c.documents[4].isModified, "never saved text comes back")
check(c.documents[2].loadError != nil && !c.documents[1].isModified, "a missing file keeps its tab")
_ = write("gone.txt", "back again")
c.checkFiles()
check(c.documents[2].loadError == nil && c.documents[2].text == "back again", "and is loaded when it is there again")
c.select(3)
spin()
check(c.current.textView.selectedRange() == NSRange(location: 15000, length: 4), "selection comes back")
check(abs(c.current.topCharacter - top) < 30, "scroll position comes back")

c.select(0)
check(c.save(c.current) && read(a) == "first file\r\nsecond line\r\nunsaved ő", "saving keeps the line endings")
check(!c.current.isModified, "saved tab is not marked")
_ = write("b.md", "changed elsewhere")
c.checkFiles()
check(c.documents[1].text == "changed elsewhere" && !c.documents[1].isModified, "outside changes are followed")
try! fm.removeItem(at: b)
c.checkFiles()
check(c.documents[1].isModified && c.documents[1].text == "changed elsewhere", "a deleted file stays in its tab as modified")
c.remove(c.documents[1])
try! c.saveSession()
check(try! fm.contentsOfDirectory(atPath: folder.appendingPathComponent("backup").path).count == 1, "old backups are deleted")

// Status bar, line numbers and colours.
let code = write("kód.py", "# árvíz\nif x == 12:\n    print('ő')\n")
c.open([code])
let py = c.current
check(c.statusBar.texts == ["Python", "Length 35, Lines 4", "Ln 1, Col 1", "Unix (LF)", "UTF-8"], "status bar: \(c.statusBar.texts)")
py.textView.setSelectedRange(NSRange(location: 12, length: 3))
check(c.statusBar.texts[2] == "Ln 2, Col 5 (3 selected)", "status bar follows the selection: \(c.statusBar.texts[2])")
func colourAt(_ d: Document, _ i: Int) -> NSColor? {
    d.textView.layoutManager!.temporaryAttribute(.foregroundColor, atCharacterIndex: i, effectiveRange: nil) as? NSColor
}
check(colourAt(py, 0) == Theme.colour(.comment) && colourAt(py, 8) == Theme.colour(.keyword) && colourAt(py, 11) == nil, "code is coloured")
type(c, "\ndef f")
check(colourAt(py, 36) == Theme.colour(.keyword) && c.statusBar.texts[1].hasSuffix("Lines 5"), "typed code is coloured and counted")
check(!py.textView.textStorage!.string.isEmpty && py.textView.textStorage!.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .black,
      "colours stay out of the text itself")
let renamed = work.appendingPathComponent("kód.txt").standardizedFileURL
check(c.write(py, to: renamed) && c.statusBar.texts[0] == "Plain text" && colourAt(py, 0) == nil, "Save As changes the language")
check(c.write(py, to: code) && colourAt(py, 0) == Theme.colour(.comment), "and back")
let big = write("big.js", (1...4000).map { "let value\($0) = 'text' // note\n" }.joined())
c.open([big])
spin()
let bigDoc = c.current, middle = bigDoc.lines.starts[2000]
check(colourAt(bigDoc, middle) == nil, "hidden lines are not coloured yet")
bigDoc.textView.scrollRangeToVisible(NSRange(location: middle, length: 1))
spin()
check(colourAt(bigDoc, middle) == Theme.colour(.keyword), "they are after scrolling")
_ = snapshot(c, "scrolled.png")
c.remove(bigDoc)
let page = write("page.html", """
<!DOCTYPE html>
<html lang="hu">
<head>
  <title>Karácsony</title>
  <style>
    /* hó */
    body:hover { color: #ff0000; margin: 0 12px; }
  </style>
</head>
<body>
  <!-- A very long comment that has to wrap to the next row in this window, so the number of the line stays at the first row only, árvíztűrő. -->
  <script>
    const re = /['"`]/g; // regex
    function start(n) { return `snow ${n + 1}`; }
  </script>
</body>
</html>

""")
c.open([page])

// Looks: the page is white in the light theme and has the colour set in Theme in the dark one.
c.select(3)
type(c, "\nárvíztűrő tükörfúrógép")
c.select(0)
type(c, "\nmodified")
c.select(c.documents.firstIndex { $0.title == "page.html" }!)
func color(_ rep: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int {
    let p = rep.colorAt(x: Int(x * Double(rep.pixelsWide)), y: Int(y * Double(rep.pixelsHigh)))!.usingColorSpace(.sRGB)!
    return Int((p.redComponent + p.greenComponent + p.blueComponent) / 3 * 255)
}
let light = snapshot(c, "light.png")
c.toggleTheme(nil)
spin(0.5)
let dark = snapshot(c, "dark.png")
func isPage(_ rep: NSBitmapImageRep, _ x: Double, _ y: Double) -> Bool {
    // The snapshot has the raw values of the screen's colour space.
    let raw = rep.colorAt(x: Int(x * Double(rep.pixelsWide)), y: Int(y * Double(rep.pixelsHigh)))!
    let p = NSColor(colorSpace: c.window!.colorSpace!, components: [raw.redComponent, raw.greenComponent, raw.blueComponent, 1], count: 4)
        .usingColorSpace(.sRGB)!
    let page = Theme.darkTheme.page
    return abs(p.redComponent - page.redComponent) < 0.02 && abs(p.greenComponent - page.greenComponent) < 0.02
        && abs(p.blueComponent - page.blueComponent) < 0.02
}
check(color(light, 0.5, 0.7) > 250 && isPage(dark, 0.5, 0.7), "the page is white, and coloured in the dark theme")
check(color(light, 0.01, 0.7) > 250 && isPage(dark, 0.01, 0.7), "so are the line numbers")
check(color(light, 0.3, 0.98) > 200 && color(dark, 0.3, 0.98) < 60, "the status bar belongs to the frame")
check(color(light, 0.8, 0.08) > 200 && color(dark, 0.8, 0.08) < 60, "the frame follows the theme")
c.toggleTheme(nil)

// Word wrap.
c.select(c.documents.firstIndex { $0.title == "page.html" }!)
func rows(_ d: Document, _ line: Int) -> Int {
    let layout = d.textView.layoutManager!, starts = d.lines.starts
    var rows = 0
    layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(forCharacterRange: NSRange(location: starts[line], length: starts[line + 1] - starts[line]),
                                                                  actualCharacterRange: nil)) { _, _, _, _, _ in rows += 1 }
    return rows
}
let wide = c.current, item = NSMenuItem(title: "", action: #selector(MainWindowController.toggleWordWrap), keyEquivalent: "")
check(rows(wide, 10) == 2 && c.validateMenuItem(item) && item.state == .on, "long lines wrap at first, and the menu shows it")
let longTab = c.documents.first { $0.title == "long.txt" }!
c.select(c.documents.firstIndex { $0 === longTab }!)
spin()
let topBefore = longTab.topCharacter
c.toggleWordWrap(nil)
spin()
check(topBefore > 1000 && abs(longTab.topCharacter - topBefore) < 30, "switching keeps the place in the text")
c.select(c.documents.firstIndex { $0 === wide }!)
spin()
_ = c.validateMenuItem(item)
check(rows(wide, 10) == 1 && item.state == .off, "without word wrap it is one row, in the other tabs too")
wide.textView.scroll(NSPoint(x: 10_000, y: 0))
spin()
check(wide.scrollView.contentView.bounds.minX > 100, "and can be scrolled sideways")
_ = snapshot(c, "nowrap.png")
c.newTab(nil)
type(c, String(repeating: "word ", count: 100) + "\nx")
check(rows(c.current, 0) == 1, "new tabs follow the setting")
c.remove(c.current)
c.select(c.documents.firstIndex { $0 === wide }!)
c.toggleWordWrap(nil)
spin()
check(rows(wide, 10) == 2 && wide.scrollView.contentView.bounds.minX == 0, "word wrap can be switched back on")
c.window!.setContentSize(NSSize(width: 600, height: 560))
spin()
check(rows(wide, 10) == 3, "and the rows follow the window's width again")
c.window!.setContentSize(NSSize(width: 900, height: 560))

// Dragging the first tab to the right, with real mouse events. The timer also runs while the tab bar follows the mouse.
// The real mouse must not take part.
c.window!.ignoresMouseEvents = true
c.window!.orderFrontRegardless()
c.select(0)
spin(0.3)
let bar = c.tabBar, first = bar.tabs[0], second = bar.tabs[1], names = c.documents.map(\.title)
let home = second.frame.minX, from = first.convert(NSPoint(x: 20, y: 15), to: nil)
func mouse(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: NSPoint(x: from.x + dx, y: from.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                       windowNumber: c.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
}
var step = 0, followed = true, positions: [CGFloat] = []
let drag = Timer(timeInterval: 0.015, repeats: true) { timer in
    step += 1
    // What is on the screen now, not where the animation will end.
    positions.append(second.layer!.presentation()?.frame.minX ?? second.frame.minX)
    if step > 1, step < 11 { followed = followed && abs(first.frame.minX - CGFloat(step - 1) * 10) < 1 }
    if step <= 10 { NSApp.postEvent(mouse(.leftMouseDragged, CGFloat(step) * 10), atStart: false) }
    if step == 25 { _ = snapshot(c, "dragging.png") }
    if step == 40 { NSApp.postEvent(mouse(.leftMouseUp, 100), atStart: false); timer.invalidate() }
}
RunLoop.main.add(drag, forMode: .common)
NSApp.discardEvents(matching: .any, before: nil)
first.mouseDown(with: mouse(.leftMouseDown, 0))
spin(0.4)
check(followed, "the dragged tab follows the mouse")
check(Set(positions.filter { $0 > 0.5 && $0 < home - 0.5 }.map { Int($0) }).count >= 3, "its neighbour slides: \(positions.map { Int($0) })")
check(c.documents.map(\.title) == [names[1], names[0]] + names[2...] && c.selected == 1, "the tabs are reordered")
check(second.frame.minX == 0 && first.frame.minX == second.frame.maxX, "every tab ends in its place")

// The x under the mouse.
let cross = c.tabBar.tabs[c.selected].closeButton
c.tabBar.tabs[c.selected].mouseEntered(with: mouse(.mouseMoved, 0))
spin(0.05)
func shown() -> Float { cross.highlight.presentation()?.opacity ?? cross.highlight.opacity }
check(shown() == 0, "the x has no background at first")
cross.setHovered(true)
var fade: [Float] = []
for _ in 0..<20 { spin(0.015); fade.append(shown()) }
check(fade.contains { $0 > 0.01 && $0 < 0.15 } && abs(fade.last! - 0.16) < 0.001, "its background fades in under the mouse")
_ = snapshot(c, "hover.png")
cross.setHovered(false)
spin(0.3)
check(shown() == 0, "and fades out")

// Double-click on the empty part of the title bar.
let small = c.window!.frame, tabCount = c.documents.count
func doubleClickTitle() {
    c.window!.sendEvent(NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: c.window!.frame.width * 0.7, y: c.window!.frame.height - 15), modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: c.window!.windowNumber, context: nil,
                                           eventNumber: 0, clickCount: 2, pressure: 0)!)
    spin(0.5)
}
UserDefaults.standard.set("None", forKey: "AppleActionOnDoubleClick")
doubleClickTitle()
check(c.window!.frame == small, "a double-click does nothing if macOS is set so")
UserDefaults.standard.set("Maximize", forKey: "AppleActionOnDoubleClick")
doubleClickTitle()
check(c.window!.frame == c.window!.screen!.visibleFrame, "a double-click on the title bar fills the screen")
doubleClickTitle()
check(c.window!.frame == small && c.documents.count == tabCount, "and another one restores the size")
UserDefaults.standard.removeObject(forKey: "AppleActionOnDoubleClick")
c.window!.orderOut(nil)

// Web addresses. The | marks the clicked character.
for (marked, expected) in [
    ("see https://exam|ple.com/a?b=1#c.", "https://example.com/a?b=1#c"), ("|http://a.hu", "http://a.hu"), ("HTTPS://A.hu/|x", "HTTPS://A.hu/x"),
    ("(www.exa|mple.com)", "https://www.example.com"), ("[a](https://a.hu/|x) b", "https://a.hu/x"),
    ("[https://a.hu](https://b|.hu)", "https://b.hu"), ("[https://a|.hu](https://b.hu)", "https://a.hu"),
    ("https://en.wikipedia.org/wiki/A_|(b)", "https://en.wikipedia.org/wiki/A_(b)"), ("<a href=\"https://a.hu/?x=1&amp;|y=2\">", "https://a.hu/?x=1&y=2"),
    ("https://a.hu/hó%20|1", "https://a.hu/h%C3%B3%201"), ("https://á|.hu/%20", "https://xn--1ca.hu/%20"), ("🙂 'https://a.hu|'", nil), ("s|ee https://a.hu", nil), ("https://a.hu| b", nil),
    ("read|me.md main.rs", nil), ("http|://", nil), ("ftp://a|.hu", nil), ("me@www.a|.hu", nil), ("a.hu|", nil),
] as [(String, String?)] {
    let index = (marked as NSString).range(of: "|").location
    let found = WebLink.find(in: marked.replacingOccurrences(of: "|", with: "") as NSString, at: index)?.absoluteString
    check(found == expected, "address in \(marked): \(found ?? "none")")
}
c.newTab(nil)
type(c, "text https://example.com/page\nlast")
spin()
let linkView = c.current.textView
var opened: [String] = []
linkView.openLink = { opened.append($0.absoluteString) }
func click(_ index: Int, count: Int = 2, flags: NSEvent.ModifierFlags = [], dx: CGFloat = 0, drag: CGFloat = 0) {
    let layout = linkView.layoutManager!
    let rect = layout.boundingRect(forGlyphRange: NSRange(location: layout.glyphIndexForCharacter(at: index), length: 1), in: linkView.textContainer!)
    let point = linkView.convert(NSPoint(x: rect.midX + linkView.textContainerOrigin.x + dx, y: rect.midY + linkView.textContainerOrigin.y), to: nil)
    func event(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x + dx, y: point.y), modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: c.window!.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
    }
    if drag != 0 { NSApp.postEvent(event(.leftMouseDragged, drag), atStart: false) }
    NSApp.postEvent(event(.leftMouseUp, drag), atStart: false)
    linkView.mouseDown(with: event(.leftMouseDown, 0))
}
click(15, count: 1)
click(1)
click(28, dx: 200)
click(15, flags: .shift)
click(15, drag: 60)
check(opened.isEmpty, "other clicks open nothing: \(opened)")
click(15)
check(opened == ["https://example.com/page"] && linkView.selectedRange().length > 0, "a double-click opens the address and selects the word")
c.remove(c.current)

// Highlighted links, in a tab without a language.
c.newTab(nil)
let links = ["https://www.lego.com/hu-hu/product/woodland-mushrooms-11505", "https://claude.ai/artifact/PpmN65CfQZHJBL8xF7WWMy#tab-try-it",
             "https://claude.ai/artifact/XGsyi7QVBXAeXLhCnSTyNi"]
type(c, "\n" + links.joined(separator: "\n\n") + "\n\nplain")
spin()
let linkDoc = c.current, linkText = linkDoc.text as NSString
func isLink(_ d: Document, _ i: Int) -> Bool {
    colourAt(d, i) == Theme.link && d.textView.layoutManager!.temporaryAttribute(.underlineStyle, atCharacterIndex: i, effectiveRange: nil) != nil
}
func highlighted() -> [Bool] { (0..<linkText.length).map { isLink(linkDoc, $0) } }
let expectedLinks = (0..<linkText.length).map { i in links.contains { NSLocationInRange(i, linkText.range(of: $0)) } }
check(highlighted() == expectedLinks, "exactly the links are highlighted")
_ = snapshot(c, "links.png")
// The whole way of the events of a double-click, through the window.
opened = []
linkDoc.textView.openLink = { opened.append($0.absoluteString) }
c.window!.orderFrontRegardless()
for link in links {
    let layout = linkDoc.textView.layoutManager!, view = linkDoc.textView
    let rect = layout.boundingRect(forGlyphRange: NSRange(location: linkText.range(of: link).location + 12, length: 1), in: view.textContainer!)
    let point = view.convert(NSPoint(x: rect.midX + view.textContainerOrigin.x, y: rect.midY + view.textContainerOrigin.y), to: nil)
    for count in 1...2 {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: c.window!.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)!, atStart: false)
        }
    }
    while let event = NSApp.nextEvent(matching: [.leftMouseDown, .leftMouseUp], until: Date().addingTimeInterval(0.2), inMode: .default, dequeue: true) {
        NSApp.sendEvent(event)
    }
}
c.window!.orderOut(nil)
check(opened == links, "a double-click opens each of them once: \(opened)")
check(NSWorkspace.shared.urlForApplication(toOpen: URL(string: links[0])!) != nil, "there is a default browser")
let linkItem = NSMenuItem(title: "", action: #selector(MainWindowController.toggleLinks), keyEquivalent: "")
_ = c.validateMenuItem(linkItem)
check(linkItem.state == .on, "the menu shows that links are highlighted")
c.toggleLinks(nil)
_ = c.validateMenuItem(linkItem)
check(!highlighted().contains(true) && linkItem.state == .off, "the highlighting can be switched off")
c.toggleLinks(nil)
check(highlighted() == expectedLinks, "and back on")
linkDoc.textView.insertText("", replacementRange: linkText.range(of: "https://www"))
check(!isLink(linkDoc, 3) && isLink(linkDoc, (linkDoc.text as NSString).range(of: links[1]).location), "a damaged address loses its highlight at once")
c.remove(linkDoc)
let commented = write("link.py", "# see https://a.hu now\n")
c.open([commented])
check(colourAt(c.current, 2) == Theme.colour(.comment) && isLink(c.current, 8) && colourAt(c.current, 19) == Theme.colour(.comment), "links stand out in code too")
c.toggleLinks(nil)
check(colourAt(c.current, 8) == Theme.colour(.comment), "and get the colour of the code back")
c.toggleLinks(nil)
c.remove(c.current)
let far = write("far.txt", (1...3000).map { "https://a.hu/\($0)\n" }.joined())
c.open([far])
spin()
c.current.textView.scrollRangeToVisible(NSRange(location: 40000, length: 1))
spin()
check(isLink(c.current, c.current.topCharacter + 2), "links are highlighted after scrolling")
c.remove(c.current)

// A damaged session is put aside, not overwritten.
try! Data("{".utf8).write(to: folder.appendingPathComponent("session.json"))
c = start()
check(c.documents.count == 1, "starts with a damaged session")
check(try! fm.contentsOfDirectory(atPath: work.path).contains { $0.hasPrefix("session damaged") }, "the damaged session is kept")

print(failures == 0 ? "All tests passed." : "\(failures) failed.")
exit(failures == 0 ? 0 : 1)
