import Foundation

/// Where the lines start. A line ends with LF, CR LF or CR.
struct LineIndex {
    private(set) var starts = [0]

    init(_ text: NSString) {
        var buffer = [UInt16](repeating: 0, count: text.length)
        text.getCharacters(&buffer, range: NSRange(location: 0, length: text.length))
        for i in buffer.indices where buffer[i] == 10 || (buffer[i] == 13 && (i + 1 == buffer.count || buffer[i + 1] != 10)) {
            starts.append(i + 1)
        }
    }

    /// The line, counted from 0, that has this character.
    func line(at location: Int) -> Int {
        var low = 0, high = starts.count
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= location { low = middle } else { high = middle }
        }
        return low
    }
}
