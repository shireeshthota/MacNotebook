import Foundation

enum TextSearch {
    static func next(
        in text: String, query: String, selection: NSRange, forward: Bool, matchCase: Bool
    ) -> NSRange? {
        guard !query.isEmpty else { return nil }
        let source = text as NSString
        let start = min(selection.location, source.length)
        let end = start + min(selection.length, source.length - start)
        let options = options(matchCase: matchCase).union(forward ? [] : .backwards)
        let initial = forward
            ? NSRange(location: end, length: source.length - end)
            : NSRange(location: 0, length: start)
        let full = NSRange(location: 0, length: source.length)
        return match(query, source: source, options: options, range: initial)
            ?? match(query, source: source, options: options, range: full)
    }

    static func exactMatch(
        in text: String, query: String, selection: NSRange, matchCase: Bool
    ) -> Bool {
        let source = text as NSString
        guard !query.isEmpty, selection.location <= source.length,
              selection.length <= source.length - selection.location, selection.length > 0 else { return false }
        return match(query, source: source, options: options(matchCase: matchCase), range: selection) == selection
    }

    static func replacingAll(
        in text: String, query: String, replacement: String, matchCase: Bool
    ) -> (text: String, count: Int) {
        guard !query.isEmpty else { return (text, 0) }
        let source = text as NSString
        let options = options(matchCase: matchCase)
        var result = ""
        var offset = 0
        var count = 0
        while let found = match(query, source: source, options: options, range: NSRange(
            location: offset, length: source.length - offset
        )) {
            result += source.substring(with: NSRange(location: offset, length: found.location - offset))
            result += replacement
            offset = NSMaxRange(found)
            count += 1
        }
        guard count > 0 else { return (text, 0) }
        result += source.substring(from: offset)
        return (result, count)
    }

    private static func options(matchCase: Bool) -> NSString.CompareOptions {
        matchCase ? .literal : [.literal, .caseInsensitive]
    }

    private static func match(
        _ query: String, source: NSString, options: NSString.CompareOptions, range: NSRange
    ) -> NSRange? {
        guard range.length > 0 else { return nil }
        let result = source.range(of: query, options: options, range: range)
        return result.location == NSNotFound || result.length == 0 ? nil : result
    }
}

struct CaretPosition {
    let line: Int
    let column: Int

    init(text: String, utf16Offset: Int) {
        let beforeCaret = String(decoding: text.utf16.prefix(max(0, utf16Offset)), as: UTF16.self)
        var line = 1
        var column = 1
        for character in beforeCaret {
            if character.isNewline {
                line += 1
                column = 1
            } else {
                column += 1
            }
        }
        self.line = line
        self.column = column
    }
}
