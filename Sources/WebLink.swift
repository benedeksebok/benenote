// Finds the web address at a place in the text.
import Foundation

enum WebLink {
    // Only what is surely an address: "main.rs" or "readme.md" could also be the name of a website.
    private static let pattern = try! NSRegularExpression(pattern: "(?:\\bhttps?://|(?<![\\w.@/-])www\\.)[^\\s<>\"'`]+", options: .caseInsensitive)
    /// Longer addresses are not looked for, so a file with one huge line is quick too.
    private static let reach = 4096

    static func find(in text: NSString, at index: Int) -> URL? {
        guard index >= 0, index < text.length else { return nil }
        return all(in: text, touching: NSRange(location: index, length: 1)).first?.url
    }

    /// The addresses that are at least partly in the range, in order.
    static func all(in text: NSString, touching range: NSRange) -> [(range: NSRange, url: URL)] {
        let start = max(range.location - reach, 0)
        let area = text.substring(with: NSRange(location: start, length: min(NSMaxRange(range) + reach, text.length) - start)) as NSString
        var found: [(range: NSRange, url: URL)] = [], position = 0
        // Something like "[https://a.hu](https://b.hu)" has a second address after the end of the first one, so the search goes on from there.
        while let match = pattern.firstMatch(in: area as String, options: .withTransparentBounds,
                                             range: NSRange(location: position, length: area.length - position))?.range {
            if start + match.location >= NSMaxRange(range) { break }
            let address = trimmed(area.substring(with: match)), length = (address as NSString).length
            position = match.location + max(length, 1)
            let place = NSRange(location: start + match.location, length: length)
            if NSMaxRange(place) > range.location, let url = url(address) { found.append((place, url)) }
        }
        return found
    }

    /// Without the punctuation of the sentence and the bracket around the address.
    private static func trimmed(_ match: String) -> String {
        var open: [Character] = [], address = ""
        let pairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]
        for c in match {
            if "([{".contains(c) { open.append(c) }
            if let opening = pairs[c] {
                guard open.last == opening else { break }
                open.removeLast()
            }
            address.append(c)
        }
        while let last = address.last, ".,;:!?*…”’".contains(last) { address.removeLast() }
        return address
    }

    private static func url(_ address: String) -> URL? {
        // In HTML the & of an address is written as &amp;.
        var string = address.replacingOccurrences(of: "&amp;", with: "&")
        if string.lowercased().hasPrefix("www.") { string = "https://" + string }
        // URL would encode the % signs again if there is an accented letter too, so the part after the host is encoded here.
        let parts = string as NSString, start = parts.range(of: "://").upperBound
        let end = parts.rangeOfCharacter(from: CharacterSet(charactersIn: "/?#"), range: NSRange(location: start, length: parts.length - start)).location
        let split = end == NSNotFound ? parts.length : end
        let allowed = CharacterSet.urlFragmentAllowed.union(CharacterSet(charactersIn: "#%"))
        guard let host = URL(string: parts.substring(to: split))?.absoluteString,
              let rest = parts.substring(from: split).addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        let url = URL(string: host + rest)
        return url?.host?.isEmpty == false ? url : nil
    }
}
