import AppKit
import XCTest
@testable import MacNotebook

final class RecoveryTests: XCTestCase {
    func testCorruptRecordDoesNotHideHealthyTabsOrChangeTheirOrder() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = record(order: 1, text: "First")
        let last = record(order: 3, text: "Last")
        try store.write(last)
        try store.write(first)

        let corrupt = store.directory.appending(path: "\(UUID().uuidString).json")
        let broken = Data("truncated record".utf8)
        try broken.write(to: corrupt)

        let loaded = try store.load()
        XCTAssertTrue(loaded.skipped)
        XCTAssertEqual(loaded.records.map(\.id), [first.id, last.id])
        XCTAssertEqual(loaded.records.map(\.text), ["First", "Last"])
        try store.remove(first.id)
        XCTAssertEqual(try store.load().records.map(\.id), [last.id])
        XCTAssertEqual(try Data(contentsOf: corrupt), broken)
    }

    @MainActor
    func testEditFailureWarnsAndRetainsLastGoodRecord() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let workspace = Workspace(recoveryStore: store)
        XCTAssertFalse(workspace.recoveryReadFailed)
        let tab = try XCTUnwrap(workspace.activeTab)
        edit(tab, "Recorded")

        let backup = directory.appending(path: "backup")
        try FileManager.default.moveItem(at: store.directory, to: backup)
        try Data().write(to: store.directory)
        edit(tab, "Not recorded yet")
        XCTAssertEqual(tab.editor.string, "Not recorded yet")
        XCTAssertEqual(workspace.recoveryIssues[tab.id], .write)
        try FileManager.default.removeItem(at: store.directory)
        try FileManager.default.moveItem(at: backup, to: store.directory)
        XCTAssertEqual(try store.load().records.map(\.text), ["Recorded"])

        edit(tab, "Recorded again")
        XCTAssertNil(workspace.recoveryIssues[tab.id])
        XCTAssertEqual(try store.load().records.map(\.text), ["Recorded again"])
    }

    @MainActor
    func testRestoresUntitledAndEmptyFileDraftButNotCleanTabs() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appending(path: "original.txt")
        let bytes = Data("Original\n".utf8)
        try bytes.write(to: original)
        let workspace = Workspace(recoveryStore: store)
        let first = try XCTUnwrap(workspace.activeTab)
        edit(first, "Untitled draft")
        workspace.newTab()
        try workspace.openFile(at: original)
        let fileTab = try XCTUnwrap(workspace.activeTab)
        edit(fileTab, "")

        let restored = Workspace(recoveryStore: store)
        XCTAssertEqual(restored.tabs.map(\.id), [first.id, fileTab.id])
        XCTAssertEqual(restored.tabs.map(\.editor.string), ["Untitled draft", ""])
        XCTAssertEqual(restored.activeTab?.id, first.id)
        let restoredFile = try XCTUnwrap(restored.tabs.last)
        XCTAssertTrue(restoredFile.isDirty)
        XCTAssertEqual(restoredFile.fileURL, original)
        XCTAssertEqual(try Data(contentsOf: original), bytes)
    }

    @MainActor
    func testChangedOrMissingOriginalRestoresAsADetachedCopy() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let changed = directory.appending(path: "changed.txt")
        let missing = directory.appending(path: "missing.txt")
        let workspace = Workspace(recoveryStore: store)
        for url in [changed, missing] {
            try Data("\u{feff}Original\r\n".utf8).write(to: url)
            try workspace.openFile(at: url)
            edit(try XCTUnwrap(workspace.activeTab), "")
        }
        let external = Data("External change".utf8)
        try external.write(to: changed)
        try FileManager.default.removeItem(at: missing)

        let restored = Workspace(recoveryStore: store)
        XCTAssertEqual(restored.tabs.map(\.title), ["Recovered: changed.txt", "Recovered: missing.txt"])
        for tab in restored.tabs {
            XCTAssertNil(tab.fileURL)
            XCTAssertTrue(tab.isDirty)
            XCTAssertTrue(tab.format.bom)
            XCTAssertEqual(tab.format.newlines, .crlf)
            XCTAssertEqual(tab.editor.string, "")
        }
        XCTAssertEqual(try Data(contentsOf: changed), external)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }

    @MainActor
    func testFailedSaveRetainsDraftAndSuccessfulSaveOnlyClearsThatTab() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appending(path: "original.txt")
        try Data("Original".utf8).write(to: original)
        let workspace = Workspace(recoveryStore: store)
        let first = try XCTUnwrap(workspace.activeTab)
        edit(first, "Other draft")
        try workspace.openFile(at: original)
        let fileTab = try XCTUnwrap(workspace.activeTab)
        edit(fileTab, "File draft")

        let external = Data("Concurrent change".utf8)
        try external.write(to: original)
        XCTAssertThrowsError(try workspace.writeTab(fileTab, to: original)) { error in
            XCTAssertEqual(error as? TextFile.Failure, .changedOnDisk)
        }
        XCTAssertEqual(try store.load().records.map(\.id), [first.id, fileTab.id])
        XCTAssertEqual(try Data(contentsOf: original), external)

        let destination = directory.appending(path: "saved.txt")
        try workspace.writeTab(fileTab, to: destination)
        XCTAssertEqual(try store.load().records.map(\.id), [first.id])
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "File draft")
    }

    @MainActor
    func testStartupClearsRecordWhenItsBytesWereAlreadySaved() throws {
        let (directory, store) = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appending(path: "original.txt")
        try Data("Original".utf8).write(to: original)
        let workspace = Workspace(recoveryStore: store)
        try workspace.openFile(at: original)
        edit(try XCTUnwrap(workspace.activeTab), "Saved without cleanup")
        try Data("Saved without cleanup".utf8).write(to: original)

        let restored = Workspace(recoveryStore: store)
        XCTAssertEqual(restored.tabs.map(\.title), ["Untitled"])
        XCTAssertTrue(try store.load().records.isEmpty)
    }

    private func scratch() throws -> (URL, RecoveryStore) {
        let directory = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return (directory, RecoveryStore(directory: directory.appending(path: "recovery")))
    }

    private func record(order: UInt64, text: String) -> RecoveryRecord {
        RecoveryRecord(id: UUID(), order: order, text: text, format: .init(), source: nil, recoveredName: nil)
    }

    @MainActor
    private func edit(_ tab: EditorTab, _ text: String) {
        tab.editor.insertText(text, replacementRange: NSRange(location: 0, length: tab.editor.string.utf16.count))
    }
}
