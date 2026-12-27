import AppKit

extension Workspace {
    func openFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try openFile(at: url)
        } catch {
            present(error, action: "Open", filename: url.lastPathComponent)
        }
    }

    func openFile(at url: URL) throws {
        let target = canonicalURL(url)
        if let existing = tabs.first(where: { $0.fileURL == target }) {
            select(existing)
            return
        }
        let bytes = try Data(contentsOf: target)
        let file = try TextFile(bytes: bytes)
        let tab = EditorTab()
        tab.editor.string = file.text
        tab.format = file.format
        tab.associateFile(target, text: file.text, bytes: bytes)
        add(tab)
    }

    func writeTab(_ tab: EditorTab, to target: URL) throws {
        guard !tabs.contains(where: { $0.id != tab.id && $0.fileURL == target }) else {
            throw TextFile.Failure.alreadyOpen
        }
        let content = tab.editor.string
        let bytes = try TextFile.encode(content, format: tab.format)
        try TextFile.write(bytes, to: target, replacing: target == tab.fileURL ? tab.diskBytes : nil)
        tab.associateFile(target, text: content, bytes: bytes)
        clearRecovery(for: tab.id)
        objectWillChange.send()
    }

    func saveActive(asNewFile: Bool = false) {
        if let tab = activeTab { save(tab, asNewFile: asNewFile) }
    }

    @discardableResult
    private func save(_ tab: EditorTab, asNewFile: Bool = false) -> Bool {
        tab.editor.unmarkText()
        let target: URL
        if let current = tab.fileURL, !asNewFile {
            target = current
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = tab.fileURL?.lastPathComponent ?? tab.recoveredName ?? "Untitled.txt"
            panel.directoryURL = tab.fileURL?.deletingLastPathComponent()
            guard panel.runModal() == .OK, let url = panel.url else { return false }
            target = canonicalURL(url)
        }

        do {
            try writeTab(tab, to: target)
            return true
        } catch {
            present(error, action: "Save", filename: target.lastPathComponent)
            return false
        }
    }

    func confirmCloseAll() -> Bool {
        // A later Cancel must preserve earlier tentative discards.
        for tab in tabs where !confirmClose(tab) { return false }
        for tab in tabs { clearRecovery(for: tab.id) }
        return true
    }

    func confirmClose(_ tab: EditorTab) -> Bool {
        tab.editor.unmarkText()
        guard tab.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(tab.title)”?"
        alert.informativeText = "If you discard the changes, they will be lost."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "Discard")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save(tab)
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func canonicalURL(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func present(_ error: Error, action: String, filename: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could not \(action.lowercased()) “\(filename)”"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
