// Colours of the window frame and of the page behind the text. The page is light in both themes.
import AppKit

private func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

struct Theme {
    let dark: Bool
    let frame, activeTab, hoverTab, border, text, dimText: NSColor
    /// Behind the text and the line numbers.
    var page: NSColor { dark ? rgb(0xf5edc9) : .white }
    /// Claude orange: the strip on the active tab and the mark of modified files.
    let accent = rgb(0xD97757)

    static let light = Theme(dark: false, frame: rgb(0xF0F0F0), activeTab: .white, hoverTab: rgb(0xE4E4E4),
                             border: rgb(0xD0D0D0), text: rgb(0x262626), dimText: rgb(0x5F5F5F))
    /// The colours of the Claude Code panel in VS Code (Dark+).
    static let darkTheme = Theme(dark: true, frame: rgb(0x252526), activeTab: rgb(0x37373D), hoverTab: rgb(0x2D2D30),
                                 border: rgb(0x454545), text: rgb(0xCCCCCC), dimText: rgb(0xA6A6A6))

    /// Colours of the text on the light page (those of VS Code Light+), the same in both themes.
    private static let colours: [TokenKind: NSColor] = [
        .comment: rgb(0x008000), .string: rgb(0xA31515), .number: rgb(0x098658), .keyword: rgb(0x0000FF), .type: rgb(0x267F99),
        .function: rgb(0x795E26), .tag: rgb(0x800000), .attribute: rgb(0x0451A5), .directive: rgb(0xAF00DB), .heading: rgb(0x800000),
    ]
    static let link = rgb(0x0B57D0)
    static func colour(_ kind: TokenKind) -> NSColor { colours[kind]! }

    static var current: Theme { UserDefaults.standard.string(forKey: "theme") == "dark" ? darkTheme : light }

    static func toggle() { UserDefaults.standard.set(current.dark ? "light" : "dark", forKey: "theme") }
}
