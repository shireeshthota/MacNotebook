import XCTest
@testable import MacNotebook

final class TextFileTests: XCTestCase {
    func testSupportedTextByteRoundTrips() throws {
        let samples = [
            ("\u{feff}👋\r\nCafe\u{301}\r\n", "👋\nCafe\u{301}\n", true, TextFile.Newlines.crlf),
            ("Hello\n終", "Hello\n終", false, .lf),
            ("", "", false, .lf)
        ]
        for (input, normalized, bom, newlines) in samples {
            let bytes = Data(input.utf8)
            let file = try TextFile(bytes: bytes)
            XCTAssertEqual(Data(file.text.utf8), Data(normalized.utf8))
            XCTAssertEqual(file.format.bom, bom)
            XCTAssertEqual(file.format.newlines, newlines)
            XCTAssertEqual(try TextFile.encode(file.text, format: file.format), bytes)
        }
    }

    func testRejectedTextDoesNotWrite() throws {
        for (bytes, expected) in [
            (Data([0xc3, 0x28]), TextFile.Failure.invalidText),
            (Data([0x61, 0x00]), .invalidText),
            (Data("a\r\nb\n".utf8), .unsupportedNewlines),
            (Data("a\rb".utf8), .unsupportedNewlines)
        ] {
            XCTAssertThrowsError(try TextFile(bytes: bytes)) { error in
                XCTAssertEqual(error as? TextFile.Failure, expected)
            }
        }
        XCTAssertThrowsError(try TextFile.encode("a\0b", format: .init()))
    }

    func testExternalFileChangePreservesDiskAndEditor() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "notes.txt")
        let baseline = Data("original".utf8)
        let external = Data("external edit".utf8)
        let local = Data("my unsaved edit".utf8)

        try TextFile.write(baseline, to: file, replacing: nil)
        try external.write(to: file)
        XCTAssertThrowsError(try TextFile.write(local, to: file, replacing: baseline)) { error in
            XCTAssertEqual(error as? TextFile.Failure, .changedOnDisk)
        }
        XCTAssertEqual(try Data(contentsOf: file), external)
        let copy = directory.appending(path: "copy.txt")
        try TextFile.write(local, to: copy, replacing: nil)
        XCTAssertEqual(try Data(contentsOf: copy), local)
    }
}
