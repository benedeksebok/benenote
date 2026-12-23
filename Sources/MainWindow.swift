import AppKit

/// With a transparent title bar, macOS notices a double-click only on the title text. This adds the empty part of the title bar.
final class MainWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        guard event.type == .leftMouseUp, event.clickCount == 2, event.locationInWindow.y > contentLayoutRect.maxY,
              let frameView = contentView?.superview, frameView.hitTest(event.locationInWindow) === frameView else { return }
        // System Settings › Desktop & Dock › Double-click a window's title bar to…
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "None": break
        case "Minimize": performMiniaturize(nil)
        default: performZoom(nil)
        }
    }
}
