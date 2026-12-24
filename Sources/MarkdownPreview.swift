// The formatted view of a Markdown tab, shown in place of its editor.
import AppKit
import UniformTypeIdentifiers
import WebKit

final class MarkdownPreview: WKWebView, WKNavigationDelegate {
    var onOpenFile: ((URL) -> Void)?
    var onDropFiles: (([URL]) -> Void)?

    /// Pages get this scheme instead of file:, so that they can reach the images beside the file and nothing else.
    private static let scheme = "benenote"
    private var base: URL?
    private var isLoaded = false
    private var text: String?
    private var html: String?

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // Only the app may run scripts, not the HTML in the file.
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.setURLSchemeHandler(ImageLoader(), forURLScheme: Self.scheme)
        super.init(frame: .zero, configuration: configuration)
        navigationDelegate = self
        allowsMagnification = true
        autoresizingMask = [.width, .height]
        // The page is light in both themes, like the editor.
        appearance = NSAppearance(named: .aqua)
        // Until the page is there, the colour behind it is visible, without a white flash.
        setValue(false, forKey: "drawsBackground")
        registerForDraggedTypes([.fileURL])
        setAccessibilityLabel("Markdown preview")
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Content

    func show(_ newText: String, of file: URL) {
        var address = URLComponents()
        (address.scheme, address.host, address.path) = (Self.scheme, "file", file.path)
        if address.url != base {
            base = address.url
            loadPage()
        }
        guard newText != text else { return }
        text = newText
        // Long texts take a while.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let html = MarkdownHTML.render(newText)
            DispatchQueue.main.async {
                guard let self, self.text == newText else { return }
                self.html = html
                self.update()
            }
        }
    }

    private func loadPage() {
        isLoaded = false
        loadHTMLString(Self.page, baseURL: base)
    }

    /// Replacing only the content keeps the scroll position.
    private func update() {
        guard isLoaded, let html else { return }
        callAsyncJavaScript("document.body.innerHTML = html", arguments: ["html": html], in: nil, in: .defaultClient)
    }

    func applyTheme() {
        guard isLoaded, let page = Theme.current.page.usingColorSpace(.sRGB) else { return }
        let colour = [page.redComponent, page.greenComponent, page.blueComponent].map { String(Int(($0 * 255).rounded())) }.joined(separator: ",")
        callAsyncJavaScript("document.documentElement.style.background = colour", arguments: ["colour": "rgb(\(colour))"], in: nil, in: .defaultClient)
    }

    private static let page = """
    <!DOCTYPE html>
    <html><head><meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src \(scheme): https: data:; style-src 'unsafe-inline'">
    <style>
    body { max-width: 820px; margin: 0 auto; padding: 24px 32px 48px; color: #1f1f1f; font: 15px/1.6 -apple-system, sans-serif; overflow-wrap: break-word; }
    body > :first-child { margin-top: 0; }
    h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1.5em 0 .6em; }
    h1 { font-size: 2em; } h2 { font-size: 1.5em; } h3 { font-size: 1.25em; } h4, h5, h6 { font-size: 1em; }
    h1, h2 { padding-bottom: .3em; border-bottom: 1px solid rgba(0,0,0,.15); }
    p, ul, ol, pre, blockquote, .table { margin: 0 0 1em; }
    ul, ol { padding-left: 1.8em; }
    li { margin: .25em 0; }
    li > p { margin: 0; } li > p + p { margin-top: .6em; }
    li > ul, li > ol { margin: 0; }
    li:has(> p > input:first-child) { list-style: none; }
    li > p > input:first-child { margin: 0 .3em 0 -1.5em; }
    a { color: #0451a5; }
    code { font: .88em ui-monospace, Menlo, monospace; background: rgba(0,0,0,.06); padding: .15em .35em; border-radius: 4px; }
    pre { background: rgba(0,0,0,.05); padding: 12px 14px; border-radius: 6px; overflow-x: auto; line-height: 1.45; }
    pre code { background: none; padding: 0; }
    blockquote { padding-left: 1em; border-left: 4px solid rgba(0,0,0,.18); color: #555; }
    blockquote > :last-child { margin-bottom: 0; }
    .table { overflow-x: auto; }
    table { border-collapse: collapse; }
    th, td { border: 1px solid rgba(0,0,0,.2); padding: 6px 12px; }
    th { background: rgba(0,0,0,.05); }
    hr { border: 0; border-top: 2px solid rgba(0,0,0,.15); margin: 1.8em 0; }
    img { max-width: 100%; }
    </style></head><body></body></html>
    """

    // MARK: Navigation

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        applyTheme()
        update()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadPage() }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        decisionHandler(policy(url, isLink: action.navigationType == .linkActivated, isOther: action.navigationType == .other))
    }

    /// The page itself never leaves the file: links open in the browser or in a tab.
    func policy(_ url: URL, isLink: Bool, isOther: Bool) -> WKNavigationActionPolicy {
        guard isLink else { return isOther && url == base ? .allow : .cancel }
        if url.scheme == Self.scheme {
            if url.fragment != nil, url.path == base?.path { return .allow }
            onOpenFile?(URL(fileURLWithPath: url.path))
        } else if ["http", "https", "mailto"].contains(url.scheme?.lowercased()) {
            NSWorkspace.shared.open(url)
        }
        return .cancel
    }

    // Reload would ask for the page at its made-up address.
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items.removeAll { $0.identifier?.rawValue == "WKMenuItemIdentifierReload" }
    }

    // MARK: Dropped files

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { droppedFiles(sender).isEmpty ? [] : .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { droppedFiles(sender).isEmpty ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDropFiles?(droppedFiles(sender))
        return true
    }
}

/// Reads the images of the page from disk.
private final class ImageLoader: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
              let data = try? Data(contentsOf: URL(fileURLWithPath: url.path)) else {
            return task.didFailWithError(URLError(.fileDoesNotExist))
        }
        task.didReceive(URLResponse(url: url, mimeType: type.preferredMIMEType, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
