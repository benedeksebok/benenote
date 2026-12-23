// Reading and writing text files without changing what the user did not touch: encoding, BOM and line endings are kept.
import Foundation

enum LineEnding: String, Codable {
    case lf, crlf, cr
    /// Several kinds in one file: the text is kept exactly as it is.
    case mixed
}

/// Identifies the version of a file on disk, to notice changes made by other apps.
struct FileStamp: Codable, Equatable {
    var modified: Double
    var size: Int

    init?(_ url: URL) {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path),
              let date = a[.modificationDate] as? Date, let size = a[.size] as? Int else { return nil }
        modified = date.timeIntervalSinceReferenceDate
        self.size = size
    }
}

struct TextFormat: Codable, Equatable {
    var encoding: UInt = String.Encoding.utf8.rawValue
    var bom = false
    var lineEnding = LineEnding.lf

    var stringEncoding: String.Encoding { String.Encoding(rawValue: encoding) }
}

enum TextFile {
    private static let boms: [(bytes: [UInt8], encoding: String.Encoding)] = [
        ([0xEF, 0xBB, 0xBF], .utf8), ([0xFF, 0xFE], .utf16LittleEndian), ([0xFE, 0xFF], .utf16BigEndian),
    ]

    static func decode(_ data: Data) -> (text: String, format: TextFormat) {
        for (bytes, encoding) in boms where data.starts(with: bytes) {
            if let s = lossless(Data(data.dropFirst(bytes.count)), encoding) { return normalized(s, encoding, bom: true) }
        }
        for encoding in [String.Encoding.utf8, .windowsCP1250] {
            if let s = lossless(data, encoding) { return normalized(s, encoding, bom: false) }
        }
        // Latin-1 maps every byte to a character, so anything can be opened and saved back unchanged.
        return normalized(String(data: data, encoding: .isoLatin1) ?? "", .isoLatin1, bom: false)
    }

    /// Returns nil when the text has characters that the encoding cannot store.
    static func encode(_ text: String, _ format: TextFormat) -> Data? {
        var s = text
        if format.lineEnding != .mixed {
            s = replace(replace(s, "\r\n", "\n"), "\r", "\n")
            if format.lineEnding == .crlf { s = replace(s, "\n", "\r\n") }
            if format.lineEnding == .cr { s = replace(s, "\n", "\r") }
        }
        guard let body = s.data(using: format.stringEncoding, allowLossyConversion: false) else { return nil }
        guard format.bom, let bom = boms.first(where: { $0.encoding == format.stringEncoding }) else { return body }
        return Data(bom.bytes) + body
    }

    private static func lossless(_ data: Data, _ encoding: String.Encoding) -> String? {
        guard let s = String(data: data, encoding: encoding), s.data(using: encoding) == data else { return nil }
        return s
    }

    private static func normalized(_ s: String, _ encoding: String.Encoding, bom: Bool) -> (String, TextFormat) {
        var crlf = 0, lf = 0, cr = 0, previous: UInt16 = 0
        for c in s.utf16 {
            if c == 10 { if previous == 13 { crlf += 1; cr -= 1 } else { lf += 1 } }
            if c == 13 { cr += 1 }
            previous = c
        }
        var format = TextFormat(encoding: encoding.rawValue, bom: bom)
        switch (crlf > 0, lf > 0, cr > 0) {
        case (false, _, false): return (s, format)
        case (true, false, false): format.lineEnding = .crlf; return (replace(s, "\r\n", "\n"), format)
        case (false, false, true): format.lineEnding = .cr; return (replace(s, "\r", "\n"), format)
        default: format.lineEnding = .mixed; return (s, format)
        }
    }

    private static func replace(_ s: String, _ a: String, _ b: String) -> String {
        let n = s as NSString
        return n.replacingOccurrences(of: a, with: b, options: .literal, range: NSRange(location: 0, length: n.length))
    }
}
