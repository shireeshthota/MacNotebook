import AppKit
import Darwin
import XCTest

final class WorkspaceTests: XCTestCase {
    @MainActor
    func testTabsKeepTextAndUndoIndependent() throws {
        let (app, recovery) = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("First")
        app.typeKey("t", modifierFlags: .command)
        editor.typeText("Second")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "")
        XCTAssertEqual(try recoveryCount(in: recovery), 1)
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertEqual(editor.value as? String, "Second")
        XCTAssertEqual(try recoveryCount(in: recovery), 2)
        app.buttons.matching(identifier: "file-tab").element(boundBy: 0).click()
        XCTAssertEqual(editor.value as? String, "First")
    }

    @MainActor
    func testDirtyTabCloseCancelAndSave() throws {
        let (app, recovery) = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("Keep these edits")
        app.typeKey("w", modifierFlags: .command)
        let cancel = app.dialogs.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.click()
        XCTAssertEqual(editor.value as? String, "Keep these edits")
        XCTAssertEqual(try recoveryCount(in: recovery), 1)

        app.typeKey("s", modifierFlags: .command)
        let nameField = savePanelApplication(in: app).textFields["saveAsNameTextField"]
        nameField.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(nameField.waitForNonExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "Keep these edits")
        XCTAssertEqual(try recoveryCount(in: recovery), 1)

        app.typeKey("w", modifierFlags: .command)
        app.dialogs.buttons["Save"].click()
        let filename = "MacNotebook-\(UUID().uuidString).txt"
        let url = URL(fileURLWithPath: "/tmp").appending(path: filename)
        defer { try? FileManager.default.removeItem(at: url) }
        savePanel(in: app, filename: filename)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "Keep these edits")
        XCTAssertEqual(editor.value as? String, "")
        XCTAssertEqual(try recoveryCount(in: recovery), 0)
    }

    @MainActor
    private func savePanel(in app: XCUIApplication, filename: String) {
        let panel = savePanelApplication(in: app)
        let nameField = panel.textFields["saveAsNameTextField"]
        panel.typeKey("g", modifierFlags: [.command, .shift])
        panel.typeText("/tmp\r")
        nameField.click()
        panel.typeKey("a", modifierFlags: .command)
        nameField.typeText(filename)
        panel.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(nameField.waitForNonExistence(timeout: 10))
    }

    @MainActor
    private func savePanelApplication(in app: XCUIApplication) -> XCUIApplication {
        // AppKit can host the Save panel outside the document application's process.
        let fieldIdentifier = "saveAsNameTextField"
        let panel: XCUIApplication
        if app.textFields[fieldIdentifier].waitForExistence(timeout: 3) {
            panel = app
        } else {
            panel = XCUIApplication(bundleIdentifier: "com.apple.appkit.xpc.openAndSavePanelService")
        }
        let nameField = panel.textFields[fieldIdentifier]
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "Save As filename field not found:\n\(panel.debugDescription)")
        return panel
    }

    @MainActor
    func testQuitCancelKeepsDirtyTabs() throws {
        let (app, recovery) = launch()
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
        XCTAssertEqual(try recoveryCount(in: recovery), 2)

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.click()
        XCTAssertEqual(editor.value as? String, "Second draft")
        XCTAssertEqual(try recoveryCount(in: recovery), 1)
    }

    @MainActor
    func testForceKillRestoresUntitledAndFileDraftsInOrder() throws {
        let (app, recovery) = launch()
        let editor = app.textViews["document-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText("Untitled draft")
        app.typeKey("t", modifierFlags: .command)
        editor.typeText("Original")
        let filename = "MacNotebook-\(UUID().uuidString).txt"
        let original = URL(fileURLWithPath: "/tmp").appending(path: filename)
        defer { try? FileManager.default.removeItem(at: original) }
        app.typeKey("s", modifierFlags: .command)
        savePanel(in: app, filename: filename)
        XCTAssertEqual(try String(contentsOf: original, encoding: .utf8), "Original")

        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("File draft")
        app.typeKey("t", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "")
        XCTAssertEqual(try recoveryCount(in: recovery), 2)

        let processes = NSRunningApplication.runningApplications(withBundleIdentifier: "com.shireeshthota.MacNotebook")
        XCTAssertEqual(processes.count, 1)
        let pid = try XCTUnwrap(processes.first).processIdentifier
        XCTAssertGreaterThan(pid, 0)
        XCTAssertEqual(kill(pid, SIGKILL), 0)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        app.launch()

        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let tabs = app.buttons.matching(identifier: "file-tab")
        XCTAssertEqual(tabs.count, 2)
        XCTAssertEqual(tabs.element(boundBy: 0).label, "Untitled")
        XCTAssertEqual(tabs.element(boundBy: 1).label, filename)
        XCTAssertEqual(editor.value as? String, "Untitled draft")
        tabs.element(boundBy: 1).click()
        XCTAssertEqual(editor.value as? String, "File draft")
        XCTAssertEqual(try String(contentsOf: original, encoding: .utf8), "Original")
    }

    @MainActor
    private func launch() -> (XCUIApplication, URL) {
        continueAfterFailure = false
        let recovery = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let app = XCUIApplication()
        app.launchEnvironment["MACNOTEBOOK_RECOVERY_DIRECTORY"] = recovery.path
        addTeardownBlock {
            try? FileManager.default.removeItem(at: recovery)
        }
        app.launch()
        return (app, recovery)
    }

    private func recoveryCount(in directory: URL) throws -> Int {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.count
    }
}
