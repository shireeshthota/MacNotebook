import Foundation

struct TextFile {
    enum Newlines: String, Codable {
        case lf, crlf
    }

    struct Format: Codable {
        var bom = false
        var newlines: Newlines = .lf
    }

    enum Failure: LocalizedError {
        case invalidText, unsupportedNewlines, changedOnDisk, alreadyOpen, coordinationFailed

        var errorDescription: String? {
            switch self {
            case .invalidText: "MacNotebook can only read and write UTF-8 text without NUL characters."
            case .unsupportedNewlines: "This file uses mixed or legacy line endings. MacNotebook requires LF or CRLF."
            case .changedOnDisk: "The original file changed or was removed. Use Save As to keep your edits in a different file."
            case .alreadyOpen: "That file is open in another tab. Choose a different location."
            case .coordinationFailed: "The system could not grant access to write the file."
            }
        }
    }

    private static let bom = Data([0xef, 0xbb, 0xbf])
    let text: String
    let format: Format

    init(bytes: Data) throws {
        let hasBOM = bytes.starts(with: Self.bom)
        let payload = hasBOM ? bytes.dropFirst(Self.bom.count) : bytes
        guard !payload.contains(0), let source = String(data: payload, encoding: .utf8) else {
            throw Failure.invalidText
        }

        let counts = payload.reduce(into: (lf: 0, cr: 0, crlf: 0, lastWasCR: false)) { counts, byte in
            if byte == 0x0a {
                counts.lf += 1
                if counts.lastWasCR { counts.crlf += 1 }
            }
            if byte == 0x0d { counts.cr += 1 }
            counts.lastWasCR = byte == 0x0d
        }
        guard counts.cr == 0 || (counts.cr == counts.crlf && counts.lf == counts.crlf) else {
            throw Failure.unsupportedNewlines
        }
        format = Format(bom: hasBOM, newlines: counts.crlf == 0 ? .lf : .crlf)
        text = Self.normalize(source)
    }

    static func normalize(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    static func encode(_ text: String, format: Format) throws -> Data {
        guard !text.utf8.contains(0) else { throw Failure.invalidText }
        let normalized = normalize(text)
        let output = format.newlines == .lf ? normalized : normalized.replacingOccurrences(of: "\n", with: "\r\n")
        var bytes = format.bom ? bom : Data()
        bytes.append(contentsOf: output.utf8)
        return bytes
    }

}
