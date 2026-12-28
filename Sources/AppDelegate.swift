import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: MainWindowController!

    // Before didFinishLaunching, because files opened from Finder arrive in between.
    func applicationWillFinishLaunching(_ notification: Notification) {
        controller = MainWindowController(store: .standard)
        NSApp.mainMenu = makeMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) { controller.checkFiles() }
    func application(_ application: NSApplication, open urls: [URL]) { controller.open(urls.filter(\.isFileURL)) }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { controller.window?.makeKeyAndOrderFront(nil) }
        return true
    }

    // Quitting asks nothing: unsaved texts are kept in the session. It only stops if they could not be stored.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        do {
            try controller.saveSession()
            return .terminateNow
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "The open tabs could not be stored."
            alert.informativeText = "Unsaved changes will be lost if you quit now.\n\n\(error.localizedDescription)"
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
            return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
        }
    }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
                 _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0, target: AnyObject? = nil) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.tag = tag
            item.target = target
        }
        typealias C = MainWindowController

        let app = submenu("BeneNote++")
        add(app, "About BeneNote++", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        app.addItem(.separator())
        add(app, "Hide BeneNote++", #selector(NSApplication.hide(_:)), "h")
        add(app, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        add(app, "Show All", #selector(NSApplication.unhideAllApplications(_:)))
        app.addItem(.separator())
        add(app, "Quit BeneNote++", #selector(NSApplication.terminate(_:)), "q")

        let file = submenu("File")
        add(file, "New", #selector(C.newTab), "n", target: controller)
        add(file, "Open…", #selector(C.openFile), "o", target: controller)
        file.addItem(.separator())
        add(file, "Save", #selector(C.saveFile), "s", target: controller)
        add(file, "Save As…", #selector(C.saveFileAs), "s", [.command, .shift], target: controller)
        file.addItem(.separator())
        add(file, "Close Tab", #selector(C.closeTab), "w", target: controller)

        let edit = submenu("Edit")
        add(edit, "Undo", Selector(("undo:")), "z")
        add(edit, "Redo", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        add(edit, "Cut", #selector(NSText.cut(_:)), "x")
        add(edit, "Copy", #selector(NSText.copy(_:)), "c")
        add(edit, "Paste", #selector(NSText.paste(_:)), "v")
        add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        let find = #selector(NSResponder.performTextFinderAction(_:))
        add(edit, "Find…", find, "f", tag: NSTextFinder.Action.showFindInterface.rawValue)
        add(edit, "Find and Replace…", find, "f", [.command, .option], tag: NSTextFinder.Action.showReplaceInterface.rawValue)
        add(edit, "Find Next", find, "g", tag: NSTextFinder.Action.nextMatch.rawValue)
        add(edit, "Find Previous", find, "g", [.command, .shift], tag: NSTextFinder.Action.previousMatch.rawValue)

        let view = submenu("View")
        add(view, "Word Wrap", #selector(C.toggleWordWrap), target: controller)
        add(view, "Highlight Links", #selector(C.toggleLinks), target: controller)
        add(view, "Markdown Preview", #selector(C.togglePreview), "v", [.command, .shift], target: controller)
        add(view, "Dark Theme", #selector(C.toggleTheme), "d", [.command, .shift], target: controller)

        let window = submenu("Window")
        add(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(window, "Zoom", #selector(NSWindow.performZoom(_:)))
        window.addItem(.separator())
        add(window, "Next Tab", #selector(C.nextTab), "\t", .control, target: controller)
        add(window, "Previous Tab", #selector(C.previousTab), "\u{19}", [.control, .shift], target: controller)
        NSApp.windowsMenu = window
        return main
    }
}
