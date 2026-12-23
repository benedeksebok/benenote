// Tests the colouring rules and their speed, without a window.
import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok    \(name)" : "FAIL  \(name)")
    if !ok { failures += 1 }
}

/// Checks the kind of the first occurrence of each piece; nil means not coloured.
func expect(_ file: String, _ text: String, _ pieces: [(String, TokenKind?)]) {
    let n = text as NSString
    let tokens = Lexer.tokens(n, Language.detect(fileName: file, text: n)!)
    for (piece, kind) in pieces {
        let at = n.range(of: piece, options: .literal).location
        let found = tokens.first { $0.range.contains(at) }?.kind
        check(found == kind, "\(file): \(piece.debugDescription) → \(kind.map { "\($0)" } ?? "plain")\(found == kind ? "" : ", got \(String(describing: found))")")
    }
}

expect("a.py", "x = f\"a # b\" # note\n'''doc\nif'''\ndef go(): return None\n@wrap\n", [("a # b", .string), ("# note", .comment), ("if", .string), ("def", .keyword), ("go", .function), ("@wrap", .directive)])
expect("a.js", "a = b / c; d = /['`]/g; e = `x ${f(`y`)} z`; let g = 1.5 // end", [("/ c", nil), ("/['", .string), (" z`", .string), ("let", .keyword), ("1.5", .number), ("// end", .comment)])
expect("a.swift", "#if DEBUG\nlet s = \"\"\"\n// no\n\"\"\"\nclass View {}", [("#if", .directive), ("// no", .string), ("class", .keyword), ("View", .type)])
expect("a.cpp", "#include <a>\nint n = 1'000; /* x\n y */ return", [("#include", .directive), ("'000", .number), (" y ", .comment), ("return", .keyword)])
expect("a.sh", "echo $# ${a#b} # note\ncat <<'EOF'\nit's if\nEOF\nif true", [("$#", .attribute), ("# note", .comment), ("it's", .string), ("if true", .keyword)])
expect("a.html", "<a href='x'>if</a><script>if (a < b) {}</script><style>p { color: red }</style><b>", [("a href", .tag), ("href", .attribute), ("'x'", .string), ("if<", nil), ("if (", .keyword), ("color", .attribute), ("b>", .tag)])
expect("a.css", "a:hover { color: #fff; width: calc(1px) } @media x {}", [("hover", .tag), ("color", .attribute), ("#fff", .number), ("calc", .function), ("@media", .keyword)])
expect("a.json", "{\"key\": \"value\", \"n\": -12, \"t\": true}", [("\"key\"", .attribute), ("\"value\"", .string), ("12", .number), ("true", .keyword)])
expect("a.yaml", "name: don't # note\nurl: http://x\n- ok: true", [("name", .attribute), ("'t", nil), ("# note", .comment), ("//x", nil), ("ok", .attribute), ("true", .keyword)])
expect("a.ini", "; note\n[part]\nkey = 5", [("; note", .comment), ("[part]", .tag), ("key", .attribute), ("5", .number)])
expect("a.md", "# Title\ntext `code` **bold**\n```\n# no\n```\n> quote", [("# Title", .heading), ("text", nil), ("`code`", .string), ("**bold", .keyword), ("# no", .string), ("> quote", .comment)])
expect("a.sql", "SELECT 'it''s' FROM t -- note", [("SELECT", .keyword), ("s'", .string), ("FROM", .keyword), ("-- note", .comment)])
expect("a.bat", "REM set\nSET a=%b%\n:: note", [("set", .comment), ("SET", .keyword), ("%b%", .attribute), (":: note", .comment)])
expect("script", "#!/bin/zsh\nif true", [("if", .keyword)])
check(Language.detect(fileName: "a.txt", text: "if") == nil && Language.detect(fileName: "new 1", text: "") == nil, "plain text stays plain")
check(LineIndex("a\nb\r\nc\rd\n").starts == [0, 2, 5, 7, 9], "line starts with every kind of line ending")

// Unfinished or random text must never crash, and tokens must be in order inside the text.
let files = "c cpp m java kt cs js ts swift go rs php py rb sh bat sql json yaml ini toml css scss html xml md".split(separator: " ").map { "a.\($0)" }
let bits = ["\"", "'", "`", "\"\"\"", "'''", "/*", "*/", "//", "#", "\\", "<", ">", "<!--", "<script>", "</script>", "<style>", "${", "{", "}", "<<EOF", "EOF",
            "\n", "\r\n", "\r", " ", "a", "if", "1.", "0", "@", "$", "%", ":", "=", "[", "]", "**", "```", "](", "-", ";", "--", "ő", "🙂", "~", "<![CDATA["]
var random = SystemRandomNumberGenerator(), valid = true
for file in files {
    let language = Language.detect(fileName: file, text: "")!
    for _ in 0..<1500 {
        let text = (0..<Int.random(in: 0...25, using: &random)).map { _ in bits.randomElement(using: &random)! }.joined() as NSString
        var last = 0
        for t in Lexer.tokens(text, language) {
            if t.range.lowerBound < last || t.range.upperBound > text.length { valid = false; print(file, text.debugDescription) }
            last = t.range.upperBound
        }
    }
}
check(valid, "random text gives ordered tokens in every language")

for (file, line) in [("a.js", "const value = call(1, 'text') / 2; // note\n"), ("a.html", "<p class=\"a\">text</p><!-- x -->\n"), ("a.css", "a { color: red; }\n")] {
    let text = String(repeating: line, count: 200_000 / line.utf16.count) as NSString
    let start = Date()
    _ = Lexer.tokens(text, Language.detect(fileName: file, text: text)!)
    let ms = Date().timeIntervalSince(start) * 1000
    check(ms < 100, "\(file): 200 000 characters in \(Int(ms)) ms")
}
print(failures == 0 ? "All syntax tests passed." : "\(failures) failed.")
exit(failures == 0 ? 0 : 1)
