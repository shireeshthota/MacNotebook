import XCTest
@testable import MacNotebook

final class EditingTests: XCTestCase {
    func testFindWrapsAndHonorsCase() {
        let text = "🙂 Note note"
        let first = NSRange(location: 3, length: 4)
        let last = NSRange(location: 8, length: 4)
        XCTAssertEqual(TextSearch.next(in: text, query: "note", selection: last, forward: true, matchCase: false), first)
        XCTAssertEqual(TextSearch.next(in: text, query: "note", selection: first, forward: false, matchCase: false), last)
        XCTAssertEqual(TextSearch.next(in: text, query: "note", selection: last, forward: true, matchCase: true), last)
        XCTAssertNil(TextSearch.next(in: text, query: "NOTE", selection: first, forward: true, matchCase: true))
    }

    func testStatusUsesLogicalLinesAndGraphemes() {
        let prefix = "first\n👩🏽‍💻e\u{301}"
        let text = prefix + " more content than fits on a display line"
        let caret = CaretPosition(text: text, utf16Offset: prefix.utf16.count)
        XCTAssertEqual(caret.line, 2)
        XCTAssertEqual(caret.column, 3)
    }

    @MainActor
    func testReplaceAllCanBeUndone() {
        let workspace = Workspace()
        let editor = workspace.activeTab!.editor
        editor.string = "👩🏽‍💻 alpha, ALPHA"
        workspace.findQuery = "alpha"
        workspace.replacement = "β"
        workspace.replaceAll()
        XCTAssertEqual(editor.string, "👩🏽‍💻 β, β")
        editor.undoManager?.undo()
        XCTAssertEqual(editor.string, "👩🏽‍💻 alpha, ALPHA")
        editor.undoManager?.redo()
        XCTAssertEqual(editor.string, "👩🏽‍💻 β, β")
    }

    @MainActor
    func testAppearanceAndFontSettingsSurviveRelaunch() {
        let prefs = EditorPreferences()
        let original = (prefs.appearance, prefs.fontFamily, prefs.fontName, prefs.fontSize, prefs.wrap)
        defer {
            prefs.appearance = original.0
            prefs.fontFamily = original.1
            prefs.fontName = original.2
            prefs.fontSize = original.3
            prefs.wrap = original.4
        }
        let workspace = Workspace()
        let tab = workspace.activeTab!
        tab.editor.string = "text"
        tab.savedText = "text"
        let expectedAppearance: EditorAppearance = original.0 == .dark ? .light : .dark
        let expectedSize = original.3 == 19 ? 20.0 : 19.0
        prefs.appearance = expectedAppearance
        prefs.fontSize = expectedSize
        let loaded = EditorPreferences()
        tab.apply(loaded)
        XCTAssertEqual(loaded.appearance, expectedAppearance)
        XCTAssertEqual(tab.editor.font?.pointSize, CGFloat(expectedSize))
        XCTAssertFalse(tab.isDirty)
    }
}
