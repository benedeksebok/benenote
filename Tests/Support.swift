// Shared by the tests that drive the real window.
import AppKit

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok    \(name)" : "FAIL  \(name)")
    if !ok { failures += 1 }
}

let work = URL(fileURLWithPath: CommandLine.arguments[1])
let fm = FileManager.default
func write(_ name: String, _ text: String) -> URL {
    let url = work.appendingPathComponent(name).standardizedFileURL
    try! Data(text.utf8).write(to: url)
    return url
}
func read(_ url: URL) -> String { String(decoding: try! Data(contentsOf: url), as: UTF8.self) }
func spin(_ seconds: Double = 0.1) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
func snapshot(_ c: MainWindowController, _ name: String) -> NSBitmapImageRep {
    let view = c.window!.contentView!.superview!
    view.layoutSubtreeIfNeeded()
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: work.appendingPathComponent(name))
    return rep
}

let folder = work.appendingPathComponent("session")
func start() -> MainWindowController {
    let c = MainWindowController(store: SessionStore(folder: folder))
    c.window!.setFrameAutosaveName("")
    c.window!.setContentSize(NSSize(width: 900, height: 560))
    spin()
    return c
}
