import XCTest

final class WorkspaceTests: XCTestCase {
    @MainActor
    func testTabsKeepTextAndUndoIndependent() {
        let app = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("First")
        app.typeKey("t", modifierFlags: .command)
        editor.typeText("Second")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "")
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertEqual(editor.value as? String, "Second")
        app.buttons.matching(identifier: "file-tab").element(boundBy: 0).click()
        XCTAssertEqual(editor.value as? String, "First")
    }

    @MainActor
    func testDirtyTabCloseCancelAndSave() throws {
        let app = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("Keep these edits")
        app.typeKey("w", modifierFlags: .command)
        let cancel = app.dialogs.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.click()
        XCTAssertEqual(editor.value as? String, "Keep these edits")

        app.typeKey("w", modifierFlags: .command)
        app.dialogs.buttons["Save"].click()
        let filename = "MacNotebook-\(UUID().uuidString).txt"
        let url = URL(fileURLWithPath: "/tmp").appending(path: filename)
        defer { try? FileManager.default.removeItem(at: url) }

        let nameField = app.textFields.matching(NSPredicate(format: "value == %@", "Untitled.txt")).firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        app.typeKey("g", modifierFlags: [.command, .shift])
        app.typeText("/tmp\r")
        nameField.click()
        app.typeKey("a", modifierFlags: .command)
        nameField.typeText(filename)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "Keep these edits")
        XCTAssertEqual(editor.value as? String, "")
    }

    @MainActor
    func testQuitCancelKeepsDirtyTabs() {
        let app = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("First draft")
        app.typeKey("t", modifierFlags: .command)
        editor.typeText("Second draft")
        app.typeKey("q", modifierFlags: .command)
        let discard = app.dialogs.buttons["Discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.click()
        let cancel = app.dialogs.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.click()
        XCTAssertEqual(editor.value as? String, "Second draft")
        app.buttons.matching(identifier: "file-tab").element(boundBy: 0).click()
        XCTAssertEqual(editor.value as? String, "First draft")
    }

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        return app
    }
}
