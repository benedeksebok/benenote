// The Markdown preview, in the real window with a temporary session folder.
// Usage: tests_preview <work folder>   Screenshots are written to the work folder.
import AppKit
import WebKit

_ = NSApplication.shared
UserDefaults.standard.set("light", forKey: "theme")

func html(_ text: String) -> String { MarkdownHTML.render(text) }
check(html("# Á b!\n\n# Á b\n") == "<h1 id=\"á-b\">Á b!</h1>\n<h1 id=\"á-b-1\">Á b</h1>\n", "headings have anchors")
check(html("a **b** `<c>` ~~d~~ [e](f%20g.md)") == "<p>a <strong>b</strong> <code>&lt;c&gt;</code> <del>d</del> <a href=\"f%20g.md\">e</a></p>\n", "inline styles")
check(html("- [x] a\n- b\n  1. c\n") == "<ul>\n<li><p><input type=\"checkbox\" disabled checked> a</p>\n</li>\n<li><p>b</p>\n<ol>\n<li value=\"1\"><p>c</p>\n</li>\n</ol>\n</li>\n</ul>\n", "lists and tasks")
let table = html("|a|b|c|\n|-|-:|-|\n||x||\n")
check(table.components(separatedBy: "<td").count == 4 && table.contains("<td style=\"text-align: right\">x</td>"), "empty table cells keep their place")
check(html("![](a.png)") == "<p><img src=\"a.png\" alt=\"\"></p>\n", "images without a description")
check(html("---\nname: x\n---\n# T\n") == "<pre><code>name: x</code></pre>\n<h1 id=\"t\">T</h1>\n", "front matter")
check(html("---\n---\n") == "" && html("") == "", "short texts")

let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
try! picture.representation(using: .png, properties: [:])!.write(to: work.appendingPathComponent("kép 1.png"))
_ = write("other.md", "# Other\n")
let md = write("őszi.md", """
# Title
Some **bold** text, `code`, a [link](https://example.com) and ![pic](k%C3%A9p%201.png)

- [x] done
- [ ] to do

| Name | Count |
|:--|--:|
| árvíz | 12 |
| | 3 |

> A quote

```swift
let a = 1 < 2
```

<script>document.title = "ran"</script><img src="x" onerror="document.title = 'ran'">

""" + (1...80).map { "Paragraph \($0)\n\n" }.joined())
func js(_ code: String) -> String {
    var result: String?
    c.current.preview!.evaluateJavaScript(code, in: nil, in: .defaultClient) { result = "\((try? $0.get()) ?? "error")" }
    for _ in 0..<100 where result == nil { spin(0.05) }
    return result ?? "timeout"
}
func waitFor(_ code: String, _ value: String) -> Bool {
    for _ in 0..<60 { if js(code) == value { return true }; spin(0.05) }
    return false
}
func webSnapshot(_ name: String) {
    var done = false
    c.current.preview!.takeSnapshot(with: nil) { image, _ in
        if let tiff = image?.tiffRepresentation { try! NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!.write(to: work.appendingPathComponent(name)) }
        done = true
    }
    for _ in 0..<100 where !done { spin(0.05) }
}
let previewItem = NSMenuItem(title: "", action: #selector(MainWindowController.togglePreview), keyEquivalent: "")
let a = write("a.txt", "first file\n")
let c = start()
c.showWindow(nil)
c.open([a])
check(c.tabBar.previewButton.isHidden && !c.validateMenuItem(previewItem), "other files have no preview button")
c.open([md])
check(!c.tabBar.previewButton.isHidden && c.validateMenuItem(previewItem), "Markdown files have one")
_ = snapshot(c, "markdown editor.png")
let mdDoc = c.current
c.tabBar.previewButton.performClick(nil)
check(mdDoc.preview?.superview != nil && mdDoc.scrollView.superview == nil, "the button shows the preview")
check(waitFor("document.querySelector('h1')?.textContent ?? ''", "Title"), "the text is formatted")
check(waitFor("String(document.querySelector('img').naturalWidth)", "40"), "images beside the file are loaded")
check(js("document.title") == "", "scripts in the file do not run")
_ = snapshot(c, "markdown preview frame.png")
webSnapshot("markdown preview.png")
c.toggleTheme(nil)
check(waitFor("getComputedStyle(document.documentElement).backgroundColor", "rgb(245, 237, 201)"), "the preview follows the theme")
webSnapshot("markdown preview dark.png")
c.toggleTheme(nil)
_ = js("scrollTo(0, 300); ''")
_ = write("őszi.md", read(md).replacingOccurrences(of: "Title", with: "New title"))
c.checkFiles()
check(waitFor("document.querySelector('h1').textContent", "New title") && js("String(scrollY)") == "300", "outside changes appear, at the same place")
c.select(0)
check(c.current.preview == nil && c.current.scrollView.superview != nil, "the other tabs keep their editor")
c.select(c.documents.firstIndex { $0 === mdDoc }!)
check(mdDoc.preview?.superview != nil && js("String(scrollY)") == "300", "the preview stays when switching tabs")
let page1 = URL(string: "benenote://file" + mdDoc.url!.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)!
check(mdDoc.preview!.policy(URL(string: page1.absoluteString + "#title")!, isLink: true, isOther: false) == .allow, "links inside the page work")
check(mdDoc.preview!.policy(URL(string: "https://example.com")!, isLink: false, isOther: true) == .cancel, "the page cannot leave by itself")
_ = js("var l = document.createElement('a'); l.href = 'other.md'; document.body.append(l); l.click(); ''")
for _ in 0..<40 where c.current === mdDoc { spin(0.05) }
check(c.current.title == "other.md" && c.current.preview != nil, "a link to another Markdown file opens its preview")
c.remove(c.current)
c.select(c.documents.firstIndex { $0 === mdDoc }!)
let asText = work.appendingPathComponent("őszi.txt").standardizedFileURL
check(c.write(mdDoc, to: asText) && mdDoc.preview == nil && mdDoc.scrollView.superview != nil && c.tabBar.previewButton.isHidden, "Save As to another type ends the preview")
check(c.write(mdDoc, to: md) && !c.tabBar.previewButton.isHidden, "and the button comes back")
c.togglePreview(nil)
c.togglePreview(nil)
check(mdDoc.preview == nil && c.window!.firstResponder === mdDoc.textView && !mdDoc.isModified, "the button goes back to the editor")
c.window!.orderOut(nil)

print(failures == 0 ? "All preview tests passed." : "\(failures) failed.")
exit(failures == 0 ? 0 : 1)
