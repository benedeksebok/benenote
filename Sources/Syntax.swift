// Finds the parts of a text to colour: comments, strings, keywords and so on. Languages are chosen by file name.
import Foundation

enum TokenKind { case comment, string, number, keyword, type, function, tag, attribute, directive, heading }

struct Token: Equatable {
    var range: Range<Int>
    var kind: TokenKind
}

struct Language {
    enum Style { case code, markup, css, markdown, properties }
    struct Quote {
        var open: String, close: String
        var escapes = true, multiline = false
    }

    var name: String
    var style = Style.code
    var lineComments: [String] = []
    var blockComment: (String, String)?
    var quotes: [Quote] = []
    var keywords: Set<String> = []
    var ignoresCase = false
    /// Names that start with a capital letter are types.
    var capitalTypes = false
    var callsAreFunctions = true
    var hasPreprocessor = false
    var hasDecorators = false
    var hasRegex = false
    var hasTemplates = false
    var isShell = false
    /// A comment sign counts only after a space or at the start of a line.
    var spacedComments = false
    var hasKeys = false

    private static let double = Quote(open: "\"", close: "\"")
    private static let single = Quote(open: "'", close: "'")

    private static func words(_ s: String) -> Set<String> { Set(s.split(whereSeparator: \.isWhitespace).map(String.init)) }

    private static func cLike(_ name: String, _ keywords: String, quotes: [Quote] = [double, single]) -> Language {
        Language(name: name, lineComments: ["//"], blockComment: ("/*", "*/"), quotes: quotes, keywords: words(keywords), capitalTypes: true)
    }

    private static let cWords = """
        auto bool break case char const continue default do double else enum extern false float for goto if inline int long nullptr NULL
        register return short signed sizeof static struct switch true typedef union unsigned void volatile while size_t
        int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t
        """
    static let c: Language = { var l = cLike("C", cWords); l.hasPreprocessor = true; return l }()
    static let cpp: Language = {
        var l = cLike("C++", cWords + """
             alignas alignof and catch class co_await co_return co_yield concept consteval constexpr const_cast decltype delete dynamic_cast
            explicit export final friend mutable namespace new noexcept not operator or override private protected public reinterpret_cast
            requires static_assert static_cast template this throw try typeid typename using virtual wchar_t
            """)
        l.hasPreprocessor = true
        return l
    }()
    static let objc: Language = {
        var l = cLike("Objective-C", cWords + " id self super nil YES NO BOOL in instancetype")
        l.hasPreprocessor = true; l.hasDecorators = true
        return l
    }()
    static let java: Language = {
        var l = cLike("Java", """
            abstract assert boolean break byte case catch char class const continue default do double else enum extends false final finally float
            for if implements import instanceof int interface long native new null package private protected public record return sealed short
            static strictfp super switch synchronized this throw throws transient true try var void volatile while yield
            """)
        l.hasDecorators = true
        return l
    }()
    static let kotlin: Language = {
        var l = cLike("Kotlin", """
            abstract as break by class companion const constructor continue data do else enum false final finally for fun if import in init inline
            interface internal is lateinit null object open operator out override package private protected public return sealed super suspend
            this throw true try typealias val var vararg when where while catch
            """, quotes: [Quote(open: "\"\"\"", close: "\"\"\"", escapes: false, multiline: true), double, single])
        l.hasDecorators = true
        return l
    }()
    static let csharp: Language = {
        var l = cLike("C#", """
            abstract as async await base bool break byte case catch char checked class const continue decimal default delegate do double else enum
            event explicit extern false finally fixed float for foreach get if implicit in int interface internal is lock long namespace new null
            object operator out override params private protected public readonly record ref return sbyte sealed set short sizeof static string
            struct switch this throw true try typeof uint ulong unchecked unsafe ushort using var virtual void volatile where while yield
            """)
        l.hasPreprocessor = true
        return l
    }()
    static let javascript: Language = {
        var l = cLike("JavaScript", """
            async await break case catch class const continue debugger default delete do else export extends false finally for from function get if
            import in instanceof let new null of return set static super switch this throw true try typeof undefined var void while with yield
            """)
        l.hasRegex = true; l.hasTemplates = true; l.hasDecorators = true
        return l
    }()
    static let typescript: Language = {
        var l = javascript
        l.name = "TypeScript"
        l.keywords.formUnion(words("""
            abstract any as asserts bigint boolean declare enum implements infer interface is keyof module namespace never number object
            override private protected public readonly satisfies string symbol type unknown
            """))
        return l
    }()
    static let swift: Language = {
        var l = cLike("Swift", """
            actor any as associatedtype async await break case catch class continue convenience default defer deinit didSet do dynamic else enum
            extension fallthrough false fileprivate final for func get guard if import in indirect init inout internal is lazy let mutating nil
            nonisolated open operator optional override private protocol public repeat required rethrows return self Self set some static struct
            subscript super switch throw throws true try typealias unowned var weak where while willSet
            """, quotes: [Quote(open: "\"\"\"", close: "\"\"\"", multiline: true), double])
        l.hasPreprocessor = true; l.hasDecorators = true
        return l
    }()
    static let go = cLike("Go", """
        any bool break byte case chan complex128 complex64 const continue default defer else error fallthrough false float32 float64 for func go
        goto if import int int16 int32 int64 int8 interface iota map nil package range return rune select string struct switch true type uint
        uint16 uint32 uint64 uint8 uintptr var
        """, quotes: [double, single, Quote(open: "`", close: "`", escapes: false, multiline: true)])
    static let rust = cLike("Rust", """
        as async await bool box break char const continue crate dyn else enum extern f32 f64 false fn for i128 i16 i32 i64 i8 if impl in isize let
        loop match mod move mut pub ref return self Self static str struct super trait true type u128 u16 u32 u64 u8 union unsafe use usize where while
        """, quotes: [Quote(open: "\"", close: "\"", multiline: true)])
    static let php: Language = {
        var l = cLike("PHP", """
            abstract and array as bool break callable case catch class clone const continue declare default do echo else elseif empty enum extends
            false final finally float fn for foreach function global goto if implements include include_once instanceof int interface isset list
            match mixed namespace new null or parent print private protected public readonly require require_once return self static string
            switch this throw trait true try unset use var void while xor yield
            """)
        l.lineComments = ["//", "#"]
        return l
    }()
    static let python: Language = Language(name: "Python", lineComments: ["#"], quotes: [
        Quote(open: "\"\"\"", close: "\"\"\"", multiline: true), Quote(open: "'''", close: "'''", multiline: true), double, single,
    ], keywords: words("""
        False None True and as assert async await break case class continue def del elif else except finally for from global if import in is
        lambda match nonlocal not or pass raise return self try while with yield
        """), capitalTypes: true, hasDecorators: true)
    static let ruby = Language(name: "Ruby", lineComments: ["#"], quotes: [double, single], keywords: words("""
        alias and begin break case class def do else elsif end ensure false for if in module next nil not or redo require rescue retry return
        self super then true undef unless until when while yield
        """), capitalTypes: true, spacedComments: true)
    static let shell = Language(name: "Shell", lineComments: ["#"], quotes: [
        Quote(open: "\"", close: "\"", multiline: true), Quote(open: "'", close: "'", escapes: false, multiline: true),
    ], keywords: words("""
        alias break case cd continue do done echo elif else esac eval exec exit export fi for function if in local read readonly return select
        set shift source then trap unset until while
        """), callsAreFunctions: false, isShell: true, spacedComments: true)
    static let batch = Language(name: "Batch", lineComments: ["::"], quotes: [double], keywords: words("""
        call cd choice cls copy defined del dir do echo else endlocal equ errorlevel exist exit for geq goto gtr if in leq lss md mkdir move neq
        nul not off on pause popd pushd rd ren rmdir set setlocal shift start timeout title
        """), ignoresCase: true, callsAreFunctions: false, spacedComments: true)
    static let sql = Language(name: "SQL", lineComments: ["--"], blockComment: ("/*", "*/"),
                              quotes: [Quote(open: "'", close: "'", escapes: false, multiline: true), double], keywords: words("""
        add all alter and as asc begin between bigint blob boolean by case char check column commit constraint create cross database date decimal
        default delete desc distinct drop else end exists false foreign from full group having if in index inner insert int integer into is join
        key left like limit not null offset on or order outer primary real references right rollback select set table text then timestamp
        transaction trigger true union unique update using values varchar view when where with
        """), ignoresCase: true)
    static let json = Language(name: "JSON", lineComments: ["//"], blockComment: ("/*", "*/"), quotes: [double],
                               keywords: ["true", "false", "null"], callsAreFunctions: false, hasKeys: true)
    static let yaml = Language(name: "YAML", style: .properties, lineComments: ["#"],
                               quotes: [double, Quote(open: "'", close: "'", escapes: false)],
                               keywords: ["true", "false", "null", "yes", "no"], spacedComments: true)
    static let ini = Language(name: "INI", style: .properties, lineComments: ["#", ";"], quotes: [double], spacedComments: true)
    static let toml = Language(name: "TOML", style: .properties, lineComments: ["#"],
                               quotes: [Quote(open: "\"\"\"", close: "\"\"\"", multiline: true), double, Quote(open: "'", close: "'", escapes: false)],
                               keywords: ["true", "false"], spacedComments: true)
    static let css = Language(name: "CSS", style: .css, blockComment: ("/*", "*/"), quotes: [double, single])
    static let scss = Language(name: "SCSS", style: .css, lineComments: ["//"], blockComment: ("/*", "*/"), quotes: [double, single], spacedComments: true)
    static let html = Language(name: "HTML", style: .markup)
    static let xml = Language(name: "XML", style: .markup)
    static let markdown = Language(name: "Markdown", style: .markdown)

    private static let byExtension: [String: Language] = {
        var map: [String: Language] = [:]
        let table: [(String, Language)] = [
            ("c h", c), ("cpp cc cxx hpp hh hxx ino", cpp), ("m mm", objc), ("java", java), ("kt kts", kotlin), ("cs", csharp),
            ("js mjs cjs jsx", javascript), ("ts tsx mts cts", typescript), ("swift", swift), ("go", go), ("rs", rust), ("php", php),
            ("py pyw pyi spec", python), ("rb", ruby), ("sh zsh bash command zshrc bashrc zprofile profile bash_profile", shell),
            ("bat cmd", batch), ("sql", sql), ("json jsonc webmanifest", json), ("yaml yml", yaml),
            ("ini cfg conf properties env editorconfig gitconfig", ini), ("toml", toml), ("css", css), ("scss less", scss),
            ("html htm xhtml vue", html), ("xml svg plist xsd xsl xslt rss entitlements storyboard", xml), ("md markdown", markdown),
        ]
        for (names, language) in table { names.split(separator: " ").forEach { map[String($0)] = language } }
        return map
    }()

    /// nil means plain text.
    static func detect(fileName: String, text: NSString) -> Language? {
        // For names like .zshrc the part after the dot counts.
        if let dot = fileName.lastIndex(of: ".") {
            return byExtension[fileName[fileName.index(after: dot)...].lowercased()]
        }
        let start = text.substring(to: min(text.length, 100))
        guard start.hasPrefix("#!"), let line = start.split(whereSeparator: \.isNewline).first else { return nil }
        if line.contains("python") { return python }
        if line.contains("node") { return javascript }
        if line.contains("ruby") { return ruby }
        return line.hasSuffix("sh") || line.contains("sh ") ? shell : nil
    }
}

struct Lexer {
    private let s: [UInt16]
    private(set) var tokens: [Token] = []

    static func tokens(_ text: NSString, _ language: Language) -> [Token] {
        var buffer = [UInt16](repeating: 0, count: text.length)
        text.getCharacters(&buffer, range: NSRange(location: 0, length: text.length))
        var lexer = Lexer(s: buffer)
        lexer.run(language, 0, buffer.count)
        return lexer.tokens
    }

    private init(s: [UInt16]) { self.s = s }

    private mutating func run(_ l: Language, _ from: Int, _ to: Int) {
        switch l.style {
        case .code: code(l, from, to)
        case .markup: markup(from, to, html: l.name == "HTML")
        case .css: css(l, from, to)
        case .markdown: markdown(from, to)
        case .properties: properties(l, from, to)
        }
    }

    // MARK: Helpers

    private mutating func add(_ a: Int, _ b: Int, _ kind: TokenKind) { if b > a { tokens.append(Token(range: a..<b, kind: kind)) } }

    private static func ch(_ c: Character) -> UInt16 { c.utf16.first! }
    private static let nl = ch("\n"), cr = ch("\r"), backslash = ch("\\"), slash = ch("/"), hash = ch("#"), at = ch("@")
    private static let colon = ch(":"), open = ch("("), dollar = ch("$"), backtick = ch("`"), lt = ch("<"), gt = ch(">"), equals = ch("=")
    private static let lbrace = ch("{"), rbrace = ch("}"), lbracket = ch("["), rbracket = ch("]"), semicolon = ch(";"), dash = ch("-")
    private static let quote = ch("\""), apostrophe = ch("'"), dot = ch("."), underscore = ch("_"), percent = ch("%"), star = ch("*"), bang = ch("!")

    private func isSpace(_ c: UInt16) -> Bool { c == 32 || c == 9 || c == Self.nl || c == Self.cr }
    private func isBreak(_ c: UInt16) -> Bool { c == Self.nl || c == Self.cr }
    private func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
    private func isLetter(_ c: UInt16) -> Bool { (c | 32) >= 97 && (c | 32) <= 122 || c == Self.underscore || c > 127 }
    private func isWord(_ c: UInt16) -> Bool { isLetter(c) || isDigit(c) }

    private func matches(_ text: String, _ i: Int, _ to: Int) -> Bool {
        var j = i
        for c in text.utf16 {
            if j >= to || s[j] != c { return false }
            j += 1
        }
        return true
    }

    private func matchesIgnoringCase(_ text: String, _ i: Int, _ to: Int) -> Bool {
        var j = i
        for c in text.utf16 {
            if j >= to || (s[j] >= 65 && s[j] <= 90 ? s[j] | 32 : s[j]) != c { return false }
            j += 1
        }
        return true
    }

    private func lineEnd(_ i: Int, _ to: Int) -> Int {
        var j = i
        while j < to, !isBreak(s[j]) { j += 1 }
        return j
    }

    private func skipBlanks(_ i: Int, _ to: Int) -> Int {
        var j = i
        while j < to, s[j] == 32 || s[j] == 9 { j += 1 }
        return j
    }

    private func wordEnd(_ i: Int, _ to: Int) -> Int {
        var j = i
        while j < to, isWord(s[j]) { j += 1 }
        return j
    }

    /// The position after `text`, or `to` when it does not occur.
    private func after(_ text: String, _ i: Int, _ to: Int) -> Int {
        let first = text.utf16.first!
        var j = i
        while j < to {
            if s[j] == first, matches(text, j, to) { return j + text.utf16.count }
            j += 1
        }
        return to
    }

    private func numberEnd(_ i: Int, _ to: Int) -> Int {
        var j = i
        while j < to {
            let joins = j + 1 < to && isDigit(s[j + 1]) && (s[j] == Self.dot || s[j] == Self.apostrophe)
            guard isWord(s[j]) || joins else { break }
            j += 1
        }
        return j
    }

    private func startsLine(_ i: Int, _ from: Int) -> Bool {
        var j = i - 1
        while j >= from, s[j] == 32 || s[j] == 9 { j -= 1 }
        return j < from || isBreak(s[j])
    }

    /// If a comment starts here, returns its end.
    private func comment(_ l: Language, _ i: Int, _ from: Int, _ to: Int) -> Int? {
        if let (a, b) = l.blockComment, matches(a, i, to) { return after(b, i + a.utf16.count, to) }
        for sign in l.lineComments where matches(sign, i, to) {
            if !l.spacedComments || i == from || isSpace(s[i - 1]) || (l.isShell && s[i - 1] == Self.semicolon) { return lineEnd(i, to) }
        }
        return nil
    }

    private func string(_ l: Language, _ i: Int, _ to: Int) -> Int? {
        for q in l.quotes where matches(q.open, i, to) {
            var j = i + q.open.utf16.count
            while j < to {
                if q.escapes, s[j] == Self.backslash { j += 2; continue }
                if !q.multiline, isBreak(s[j]) { return j }
                if matches(q.close, j, to) { return j + q.close.utf16.count }
                j += 1
            }
            return to
        }
        return nil
    }

    /// A JavaScript `template`, which can have code with further templates in ${…}.
    private func template(_ i: Int, _ to: Int, _ level: Int = 0) -> Int {
        var j = i + 1, braces = 0
        while j < to {
            let c = s[j]
            if c == Self.backslash { j += 2; continue }
            if braces == 0 {
                if c == Self.backtick { return j + 1 }
                if c == Self.dollar, j + 1 < to, s[j + 1] == Self.lbrace { braces = 1; j += 1 }
            } else if c == Self.lbrace { braces += 1 } else if c == Self.rbrace { braces -= 1 } else if c == Self.backtick, level < 20 {
                j = template(j, to, level + 1)
                continue
            }
            j += 1
        }
        return to
    }

    private func regex(_ i: Int, _ to: Int) -> Int? {
        var j = i + 1, inClass = false
        while j < to, !isBreak(s[j]) {
            if s[j] == Self.backslash { j += 2; continue }
            if s[j] == Self.lbracket { inClass = true }
            if s[j] == Self.rbracket { inClass = false }
            if s[j] == Self.slash, !inClass { return wordEnd(j + 1, to) }
            j += 1
        }
        return nil
    }

    // MARK: Programming languages

    private mutating func code(_ l: Language, _ from: Int, _ to: Int) {
        var i = from
        // Whether a value ended before this point; then a slash divides and does not start a regular expression.
        var afterValue = false
        var heredoc: (word: [UInt16], indented: Bool)?
        while i < to {
            let c = s[i]
            if isSpace(c) {
                i += 1
                if c == Self.nl, let h = heredoc {
                    let start = i
                    while i < to {
                        let end = lineEnd(i, to)
                        var first = i
                        if h.indented { while first < end, s[first] == 9 { first += 1 } }
                        let done = s[first..<end].elementsEqual(h.word)
                        i = done ? end : min(end + 1, to)
                        if done { break }
                    }
                    add(start, i, .string)
                    heredoc = nil
                }
                continue
            }
            if let end = comment(l, i, from, to) { add(i, end, .comment); i = end; continue }
            if l.hasTemplates, c == Self.backtick {
                let end = min(template(i, to), to)
                add(i, end, .string); i = end; afterValue = true
                continue
            }
            if let e = string(l, i, to) {
                let end = min(e, to)
                let next = skipBlanks(end, to)
                add(i, end, l.hasKeys && next < to && s[next] == Self.colon ? .attribute : .string)
                i = end; afterValue = true
                continue
            }
            if l.hasRegex, c == Self.slash, !afterValue, let end = regex(i, to) {
                add(i, min(end, to), .string); i = min(end, to); afterValue = true
                continue
            }
            if l.isShell {
                if c == Self.backslash { i = min(i + 2, to); continue }
                if c == Self.dollar {
                    var end = wordEnd(i + 1, to)
                    if i + 1 < to, s[i + 1] == Self.lbrace {
                        end = i + 2
                        while end < to, s[end] != Self.rbrace, !isBreak(s[end]) { end += 1 }
                        end = min(end + 1, to)
                    } else if end == i + 1, end < to, !isSpace(s[end]), s[end] != Self.open, s[end] != Self.quote, s[end] != Self.apostrophe { end += 1 }
                    add(i, end, .attribute); i = max(end, i + 1)
                    continue
                }
                if matches("<<", i, to) {
                    if matches("<<<", i, to) { i += 3; continue }
                    var j = i + 2
                    let indented = j < to && s[j] == Self.dash
                    if indented { j += 1 }
                    j = skipBlanks(j, to)
                    if j < to, s[j] == Self.quote || s[j] == Self.apostrophe || s[j] == Self.backslash { j += 1 }
                    let end = wordEnd(j, to)
                    if end > j, isLetter(s[j]) {
                        heredoc = (Array(s[j..<end]), indented)
                        i = end < to && (s[end] == Self.quote || s[end] == Self.apostrophe) ? end + 1 : end
                    } else { i += 2 }
                    continue
                }
            }
            if l.name == "Batch", c == Self.percent {
                var end = i + 1
                while end < to, isWord(s[end]) || s[end] == Self.percent || s[end] == 126 { end += 1 }
                add(i, end, .attribute); i = end
                continue
            }
            if l.hasPreprocessor, c == Self.hash, startsLine(i, from) {
                let end = wordEnd(skipBlanks(i + 1, to), to)
                add(i, end, .directive); i = max(end, i + 1); afterValue = false
                continue
            }
            if l.hasDecorators, c == Self.at, i + 1 < to, isLetter(s[i + 1]) {
                let end = wordEnd(i + 1, to)
                add(i, end, .directive); i = end; afterValue = false
                continue
            }
            if isDigit(c) {
                let end = numberEnd(i, to)
                add(i, end, .number); i = end; afterValue = true
                continue
            }
            if isLetter(c) || c == Self.dollar {
                let end = max(wordEnd(i + 1, to), i + 1)
                let word = String(decoding: s[i..<end], as: UTF16.self)
                let key = l.ignoresCase ? word.lowercased() : word
                let isMember = i > from && s[i - 1] == Self.dot
                afterValue = true
                if l.name == "Batch", key == "rem" {
                    let last = lineEnd(i, to)
                    add(i, last, .comment); i = last
                    continue
                }
                if !isMember, l.keywords.contains(key) {
                    add(i, end, .keyword)
                    afterValue = ["this", "self", "super", "true", "false", "null", "undefined"].contains(key)
                } else if l.capitalTypes, c >= 65, c <= 90 {
                    add(i, end, .type)
                } else if l.callsAreFunctions, end < to, s[end] == Self.open {
                    add(i, end, .function)
                }
                i = end
                continue
            }
            afterValue = c == 41 || c == Self.rbracket || c == Self.rbrace
            i += 1
        }
    }

    // MARK: HTML and XML

    private mutating func markup(_ from: Int, _ to: Int, html: Bool) {
        var i = from
        while i < to {
            guard s[i] == Self.lt else { i += 1; continue }
            if matches("<!--", i, to) { let e = after("-->", i + 4, to); add(i, e, .comment); i = e; continue }
            if matches("<![CDATA[", i, to) { let e = after("]]>", i + 9, to); add(i, e, .string); i = e; continue }
            var j = i + 1
            if j < to, s[j] == Self.slash || s[j] == Self.bang || s[j] == 63 { j += 1 }
            guard j < to, isLetter(s[j]) else { i += 1; continue }
            let name = j
            while j < to, isWord(s[j]) || s[j] == Self.dash || s[j] == Self.colon || s[j] == Self.dot { j += 1 }
            let nameEnd = j
            add(i, j, .tag)
            while j < to, s[j] != Self.gt {
                if s[j] == Self.quote || s[j] == Self.apostrophe {
                    let q = s[j]
                    var e = j + 1
                    while e < to, s[e] != q { e += 1 }
                    e = min(e + 1, to)
                    add(j, e, .string); j = e
                } else if isLetter(s[j]) {
                    var e = j
                    while e < to, isWord(s[e]) || s[e] == Self.dash || s[e] == Self.colon || s[e] == Self.dot { e += 1 }
                    add(j, e, .attribute); j = e
                } else if s[j] == Self.lt { break } else { j += 1 }
            }
            let closed = j < to && s[j] == Self.gt
            if closed { add(j > i && s[j - 1] == Self.slash ? j - 1 : j, j + 1, .tag); j += 1 }
            i = j
            // Scripts and styles inside a page have their own language.
            guard html, closed, s[name - 1] == Self.lt, s[max(j - 2, 0)] != Self.slash else { continue }
            for (tag, language) in [("script", Language.javascript), ("style", Language.css)]
            where nameEnd - name == tag.utf16.count && matchesIgnoringCase(tag, name, to) {
                var end = i
                while end < to, !(s[end] == Self.lt && matchesIgnoringCase("</" + tag, end, to)) { end += 1 }
                run(language, i, end)
                i = end
            }
        }
    }

    // MARK: CSS

    private mutating func css(_ l: Language, _ from: Int, _ to: Int) {
        var i = from, depth = 0, inValue = false
        func isName(_ c: UInt16) -> Bool { isWord(c) || c == Self.dash }
        while i < to {
            let c = s[i]
            if let e = comment(l, i, from, to) { add(i, e, .comment); i = e; continue }
            if let e = string(l, i, to) { add(i, min(e, to), .string); i = min(e, to); continue }
            if c == Self.lbrace { depth += 1; inValue = false }
            if c == Self.rbrace { depth = max(depth - 1, 0); inValue = false }
            if c == Self.semicolon { inValue = false }
            var e = i + 1
            if c == Self.at || (c == Self.dollar && l.name == "SCSS") || (!inValue && (c == Self.dot || c == Self.hash)) || (inValue && c == Self.hash) {
                while e < to, isName(s[e]) { e += 1 }
                if e > i + 1 { add(i, e, c == Self.at ? .keyword : c == Self.dollar ? .attribute : inValue ? .number : .type) }
            } else if isDigit(c) {
                e = numberEnd(i, to)
                if e < to, s[e] == Self.percent { e += 1 }
                add(i, e, .number)
            } else if isLetter(c) || c == Self.dash {
                while e < to, isName(s[e]) { e += 1 }
                let next = skipBlanks(e, to)
                if inValue {
                    if e < to, s[e] == Self.open { add(i, e, .function) }
                } else if depth > 0, next < to, s[next] == Self.colon, isDeclaration(next, to) {
                    add(i, e, .attribute)
                    inValue = true
                } else if c != Self.dash || e > i + 1 {
                    add(i, e, .tag)
                }
            }
            i = e
        }
    }

    /// "color: red;" is a declaration, "a:hover {" is not.
    private func isDeclaration(_ i: Int, _ to: Int) -> Bool {
        for j in i..<min(i + 400, to) {
            if s[j] == Self.semicolon || s[j] == Self.rbrace { return true }
            if s[j] == Self.lbrace { return false }
        }
        return true
    }

    // MARK: Markdown

    private mutating func markdown(_ from: Int, _ to: Int) {
        var i = from, fence: String?
        while i < to {
            let end = lineEnd(i, to), first = skipBlanks(i, end)
            defer { i = end + 1 }
            if let f = fence {
                add(i, end, .string)
                if matches(f, first, end) { fence = nil }
                continue
            }
            guard first < end else { continue }
            if let f = ["```", "~~~"].first(where: { matches($0, first, end) }) { fence = f; add(i, end, .string); continue }
            var j = first
            while j < end, s[j] == Self.hash { j += 1 }
            if j > first, j - first <= 6, j == end || isSpace(s[j]) { add(i, end, .heading); continue }
            if s[first] == Self.gt { add(i, end, .comment); continue }
            j = first
            if first + 1 < end, isSpace(s[first + 1]), s[first] == Self.dash || s[first] == Self.star || s[first] == 43 {
                add(first, first + 1, .keyword)
                j = first + 1
            }
            while j < end {
                if s[j] == Self.backtick {
                    let e = after("`", j + 1, end)
                    if s[e - 1] == Self.backtick, e > j + 1 { add(j, e, .string); j = e; continue }
                } else if matches("**", j, end) {
                    let e = after("**", j + 2, end)
                    if e >= j + 4, matches("**", e - 2, end) { add(j, e, .keyword); j = e; continue }
                } else if s[j] == Self.rbracket, j + 1 < end, s[j + 1] == Self.open {
                    let e = after(")", j + 2, end)
                    add(j + 1, e, .function); j = e
                    continue
                } else if matches("http://", j, end) || matches("https://", j, end) {
                    var e = j
                    while e < end, !isSpace(s[e]), s[e] != 41, s[e] != Self.gt, s[e] != Self.quote { e += 1 }
                    add(j, e, .function); j = e
                    continue
                }
                j += 1
            }
        }
    }

    // MARK: INI, TOML and YAML

    private mutating func properties(_ l: Language, _ from: Int, _ to: Int) {
        let yaml = l.name == "YAML", separator = yaml ? Self.colon : Self.equals
        var i = from
        while i < to {
            // One line at a time; a multi-line string can end on a later line.
            let end = lineEnd(i, to)
            var j = skipBlanks(i, end)
            if yaml { while j + 1 < end, s[j] == Self.dash, isSpace(s[j + 1]) { j = skipBlanks(j + 1, end) } }
            if !yaml, j < end, s[j] == Self.lbracket {
                let e = after("]", j, end)
                add(j, e, .tag); j = e
            } else if j < end, comment(l, j, from, to) == nil {
                var k = j
                while k < end, s[k] != separator || (yaml && k + 1 < end && !isSpace(s[k + 1])) {
                    if s[k] == Self.hash { k = end; break }
                    k += 1
                }
                if k < end { add(j, k, .attribute); j = k + 1 }
            }
            while j < end {
                let boundary = j == from || !isWord(s[j - 1])
                if let e = comment(l, j, from, to) { add(j, e, .comment); j = e }
                else if boundary, let e = string(l, j, to) { add(j, min(e, to), .string); j = min(e, to) }
                else if isWord(s[j]) {
                    let e = numberEnd(j, end)
                    if isDigit(s[j]) { add(j, e, .number) }
                    else if l.keywords.contains(String(decoding: s[j..<e], as: UTF16.self)) { add(j, e, .keyword) }
                    j = e
                } else { j += 1 }
            }
            i = max(end, j)
            if i < to, isBreak(s[i]) { i += 1 }
        }
    }
}
