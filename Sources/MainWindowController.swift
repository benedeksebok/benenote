// The window: tabs on top, the editor of the selected tab below. Opening, saving, closing and the session are here.
import AppKit
import UniformTypeIdentifiers

final class MainWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate, NSMenuItemValidation {
    private let store: SessionStore
    private(set) var documents: [Document] = []
    private(set) var selected = 0
    let tabBar = TabBar()
    let statusBar = StatusBar(frame: NSRect(x: 0, y: 0, width: 1000, height: StatusBar.height))
    private let editorArea = NSView()
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private var sessionTimer: Timer?

    var current: Document { documents[selected] }

    init(store: SessionStore) {
        self.store = store
        let window = MainWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                                styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        super.init(window: window)
        window.minSize = NSSize(width: 360, height: 240)
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.titlebarAppearsTransparent = true
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Main")

        let content = window.contentView!
        tabBar.frame = NSRect(x: 0, y: content.bounds.height - TabBar.height, width: content.bounds.width, height: TabBar.height)
        tabBar.autoresizingMask = [.width, .minYMargin]
        statusBar.frame = NSRect(x: 0, y: 0, width: content.bounds.width, height: StatusBar.height)
        statusBar.autoresizingMask = [.width, .maxYMargin]
        editorArea.frame = NSRect(x: 0, y: StatusBar.height, width: content.bounds.width,
                                  height: content.bounds.height - TabBar.height - StatusBar.height)
        editorArea.autoresizingMask = [.width, .height]
        editorArea.wantsLayer = true
        content.addSubview(editorArea)
        content.addSubview(tabBar)
        content.addSubview(statusBar)

        errorLabel.alignment = .center
        errorLabel.textColor = NSColor(white: 0.35, alpha: 1)
        errorLabel.autoresizingMask = [.width, .minYMargin, .maxYMargin]

        tabBar.onSelect = { [weak self] in self?.select($0) }
        tabBar.onClose = { [weak self] in self?.close($0) }
        tabBar.onMove = { [weak self] in self?.move($0, $1) }
        tabBar.onNew = { [weak self] in self?.newTab(nil) }
        tabBar.onToggleTheme = { [weak self] in self?.toggleTheme(nil) }
        tabBar.onTogglePreview = { [weak self] in self?.togglePreview(nil) }
        tabBar.onDropFiles = { [weak self] in self?.open($0) }
        tabBar.menuForTab = { [weak self] in self?.menu($0) }

        restoreSession()
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Session

    private func restoreSession() {
        let session = store.load()
        for tab in session.tabs {
            let doc = Document(id: tab.id, url: tab.path.map { URL(fileURLWithPath: $0) }, untitledName: tab.untitledName ?? "")
            attach(doc)
            if tab.modified, let text = store.backup(tab.id) {
                doc.restore(text)
                doc.format = tab.format
                doc.stamp = tab.stamp
            } else if doc.url != nil {
                tryLoad(doc)
            }
            doc.pendingPosition = (NSRange(location: tab.selectionStart, length: tab.selectionLength), tab.topCharacter)
            documents.append(doc)
        }
        if documents.isEmpty { documents.append(makeUntitled()) }
        show(min(max(session.selected, 0), documents.count - 1))
    }

    /// Writes the session soon, so that even a crash loses no more than a moment of typing.
    private func sessionChanged() {
        guard sessionTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: false) { [weak self] _ in
            self?.sessionTimer = nil
            try? self?.saveSession()
        }
        RunLoop.main.add(timer, forMode: .common)
        sessionTimer = timer
    }

    func saveSession() throws {
        for doc in documents where doc.isModified && doc.backupIsStale {
            try store.writeBackup(doc.id, doc.text)
            doc.backupIsStale = false
        }
        try store.save(Session(selected: selected, tabs: documents.map { $0.sessionTab() }))
    }

    // MARK: Tabs

    private func attach(_ doc: Document) {
        doc.textView.delegate = self
        doc.textView.onDropFiles = { [weak self] in self?.open($0) }
    }

    private func makeUntitled() -> Document {
        let used = Set(documents.filter { $0.url == nil }.map(\.untitledName))
        let doc = Document(untitledName: (1...).lazy.map { "new \($0)" }.first { !used.contains($0) }!)
        attach(doc)
        return doc
    }

    private func show(_ index: Int) {
        selected = index
        let doc = current
        // Save As can turn a Markdown file into something else.
        if !doc.isMarkdown { doc.preview = nil }
        let content: NSView = doc.loadError != nil ? errorLabel : doc.preview ?? doc.scrollView
        if content.superview !== editorArea {
            editorArea.subviews.forEach { $0.removeFromSuperview() }
            content.frame = content === errorLabel ? editorArea.bounds.insetBy(dx: 40, dy: max(editorArea.bounds.height / 2 - 40, 0)) : editorArea.bounds
            editorArea.addSubview(content)
        }
        if let error = doc.loadError {
            errorLabel.stringValue = "\(doc.url?.path ?? doc.title)\n\n\(error)"
        } else if let preview = doc.preview, let url = doc.url {
            window?.makeFirstResponder(preview)
            preview.show(doc.text, of: url)
        } else {
            window?.makeFirstResponder(doc.textView)
            doc.applyPendingPosition()
            doc.highlighter.colourVisible()
        }
        refreshTabs()
    }

    func refreshTabs() {
        tabBar.updatePreviewButton(visible: current.isMarkdown, active: current.preview != nil)
        tabBar.update(documents.map {
            TabInfo(title: $0.title, tooltip: $0.url?.path ?? $0.title, modified: $0.isModified, unavailable: $0.loadError != nil)
        }, selected: selected)
        window?.title = "\(current.title) – BeneNote++"
        window?.representedURL = current.url
        window?.isDocumentEdited = current.isModified
        statusBar.update(current)
    }

    func select(_ index: Int) {
        guard documents.indices.contains(index) else { return }
        if index != selected { show(index); sessionChanged() }
    }

    private func move(_ from: Int, _ to: Int) {
        let doc = current
        documents.insert(documents.remove(at: from), at: to)
        selected = documents.firstIndex { $0 === doc }!
        refreshTabs()
        sessionChanged()
    }

    private func close(_ index: Int) {
        guard documents.indices.contains(index) else { return }
        let doc = documents[index]
        if doc.isModified {
            select(index)
            let alert = NSAlert()
            alert.messageText = "Save the changes to “\(doc.title)”?"
            alert.informativeText = "Your changes will be lost if you close the tab without saving."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Don’t Save").hasDestructiveAction = true
            switch alert.runModal() {
            case .alertFirstButtonReturn: if !save(doc) { return }
            case .alertThirdButtonReturn: break
            default: return
            }
        }
        remove(doc)
    }

    func remove(_ doc: Document) {
        guard let index = documents.firstIndex(where: { $0 === doc }) else { return }
        documents.remove(at: index)
        if documents.isEmpty { documents.append(makeUntitled()) }
        show(min(index < selected ? selected - 1 : selected, documents.count - 1))
        sessionChanged()
    }

    private func menu(_ index: Int) -> NSMenu? {
        let menu = NSMenu()
        for (title, action) in [("Close", #selector(closeFromMenu)), ("Reveal in Finder", #selector(revealFromMenu))] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = index
        }
        return menu
    }

    @objc private func closeFromMenu(_ sender: NSMenuItem) { close(sender.tag) }
    @objc private func revealFromMenu(_ sender: NSMenuItem) {
        if let url = documents[sender.tag].url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    // MARK: Opening and saving

    private func tryLoad(_ doc: Document) {
        do { try doc.load() } catch { doc.loadError = error.localizedDescription }
    }

    func open(_ urls: [URL]) {
        var failures: [String] = []
        for url in urls.map(\.standardizedFileURL) {
            if let index = documents.firstIndex(where: { $0.url?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath() }) {
                show(index)
                continue
            }
            let doc = Document(url: url)
            attach(doc)
            do { try doc.load() } catch { failures.append(error.localizedDescription); continue }
            doc.textView.setSelectedRange(NSRange(location: 0, length: 0))
            // An empty new tab gives its place to the opened file.
            if current.isPristine { documents[selected] = doc; show(selected) } else {
                documents.insert(doc, at: selected + 1)
                show(selected + 1)
            }
        }
        sessionChanged()
        if !failures.isEmpty { warn("Could not open the file.", failures.joined(separator: "\n")) }
    }

    private func warn(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    private func confirm(_ title: String, _ text: String, _ button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    @discardableResult
    func save(_ doc: Document) -> Bool {
        guard doc.loadError == nil else { return false }
        guard let url = doc.url else { return saveAs(doc) }
        if let onDisk = FileStamp(url), onDisk != doc.stamp,
           !confirm("“\(doc.title)” was changed by another app.", "Saving replaces that version with the text in this tab.", "Replace") {
            return false
        }
        return write(doc, to: url)
    }

    private func saveAs(_ doc: Document) -> Bool {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.url?.lastPathComponent ?? doc.untitledName + ".txt"
        panel.directoryURL = doc.url?.deletingLastPathComponent()
        panel.isExtensionHidden = false
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        return write(doc, to: url)
    }

    func write(_ doc: Document, to url: URL) -> Bool {
        var format = doc.format
        var data = TextFile.encode(doc.text, format)
        if data == nil {
            let name = String.localizedName(of: format.stringEncoding)
            guard confirm("Some characters cannot be stored in this file’s encoding (\(name)).",
                          "The file can be saved as UTF-8 instead.", "Save as UTF-8") else { return false }
            format.encoding = String.Encoding.utf8.rawValue
            data = TextFile.encode(doc.text, format)
        }
        do {
            // The file is written in place, which keeps its permissions, tags and links.
            // The session has a copy of the text by then, in case writing is interrupted.
            if doc.isModified { try saveSession() }
            try data!.write(to: url)
        } catch {
            warn("Could not save “\(url.lastPathComponent)”.", error.localizedDescription)
            return false
        }
        doc.url = url
        doc.format = format
        doc.stamp = FileStamp(url)
        doc.detectLanguage()
        doc.textView.breakUndoCoalescing()
        doc.markSaved()
        if doc === current, doc.preview != nil { show(selected) } else { refreshTabs() }
        sessionChanged()
        return true
    }

    /// Follows changes made by other apps. Modified tabs are left alone; saving them asks first.
    func checkFiles() {
        var changed = false
        for doc in documents {
            guard let url = doc.url else { continue }
            let onDisk = FileStamp(url)
            if doc.loadError != nil {
                tryLoad(doc)
                changed = changed || doc.loadError == nil
            } else if !doc.isModified, onDisk != doc.stamp {
                if onDisk == nil { doc.markLost() } else { try? doc.load() }
                changed = true
            }
        }
        if changed { show(selected); sessionChanged() }
    }

    // MARK: Menu actions

    @objc func newTab(_ sender: Any?) {
        documents.append(makeUntitled())
        show(documents.count - 1)
        sessionChanged()
    }

    @objc func openFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.directoryURL = current.url?.deletingLastPathComponent()
        if panel.runModal() == .OK { open(panel.urls) }
    }

    @objc func saveFile(_ sender: Any?) { save(current) }
    @objc func saveFileAs(_ sender: Any?) { _ = saveAs(current) }
    @objc func closeTab(_ sender: Any?) { close(selected) }
    @objc func nextTab(_ sender: Any?) { select((selected + 1) % documents.count) }
    @objc func previousTab(_ sender: Any?) { select((selected + documents.count - 1) % documents.count) }

    @objc func toggleTheme(_ sender: Any?) {
        Theme.toggle()
        applyTheme()
    }

    @objc func toggleWordWrap(_ sender: Any?) {
        Document.wrapsLines.toggle()
        documents.forEach { $0.applyWordWrap() }
        show(selected)
    }

    @objc func toggleLinks(_ sender: Any?) {
        Highlighter.showsLinks.toggle()
        documents.forEach { $0.highlighter.linksToggled() }
    }

    @objc func togglePreview(_ sender: Any?) {
        let doc = current
        if doc.preview != nil { doc.preview = nil } else if doc.isMarkdown { showPreview(doc) }
        show(selected)
    }

    private func showPreview(_ doc: Document) {
        let preview = MarkdownPreview()
        preview.onOpenFile = { [weak self] in self?.openLinked($0) }
        preview.onDropFiles = { [weak self] in self?.open($0) }
        doc.preview = preview
    }

    /// A link in a preview: Markdown continues as a preview, other texts open in the editor, and the rest is only shown in Finder.
    func openLinked(_ url: URL) {
        let isText = Language.detect(fileName: url.lastPathComponent, text: "") != nil
            || UTType(filenameExtension: url.pathExtension)?.conforms(to: .text) == true
        guard isText || !FileManager.default.fileExists(atPath: url.path) else {
            return NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        let before = current
        open([url])
        if current !== before, current.isMarkdown, current.preview == nil { togglePreview(nil) }
    }

    private func applyTheme() {
        let theme = Theme.current
        // Also colours menus, dialogs and the find bar. The text views have their own, light appearance.
        NSApp.appearance = NSAppearance(named: theme.dark ? .darkAqua : .aqua)
        window?.backgroundColor = theme.frame
        tabBar.applyTheme()
        statusBar.applyTheme()
        editorArea.layer?.backgroundColor = theme.page.cgColor
        documents.forEach { $0.applyTheme() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleTheme): item.state = Theme.current.dark ? .on : .off
        case #selector(toggleWordWrap): item.state = Document.wrapsLines ? .on : .off
        case #selector(toggleLinks): item.state = Highlighter.showsLinks ? .on : .off
        case #selector(togglePreview):
            item.state = current.preview != nil ? .on : .off
            return current.isMarkdown
        case #selector(saveFile), #selector(saveFileAs): return current.loadError == nil
        case #selector(revealFromMenu): return documents.indices.contains(item.tag) && documents[item.tag].url != nil
        default: break
        }
        return true
    }

    // MARK: Delegates

    func textDidChange(_ notification: Notification) {
        guard let doc = (notification.object as? EditorTextView)?.document else { return }
        let before = doc.isModified
        doc.textChanged()
        if doc.isModified != before { refreshTabs() }
        if doc === current { statusBar.update(doc) }
        sessionChanged()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard let doc = (notification.object as? EditorTextView)?.document else { return }
        doc.selectionChanged()
        if documents.indices.contains(selected), doc === current { statusBar.update(doc) }
    }

    func undoManager(for view: NSTextView) -> UndoManager? { (view as? EditorTextView)?.document?.undoManager }

    // There is one window; closing it quits the app, and the tabs come back next time.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
}
