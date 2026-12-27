import AppKit

enum FindMode {
    case find, replace
}

extension Workspace {
    func showFind(_ mode: FindMode) {
        findMode = mode
        findFeedback = ""
        findFocus += 1
    }

    func dismissFind() {
        findMode = nil
        activeTab?.focus()
    }

    func find(forward: Bool) {
        guard let editor = activeTab?.editor, !findQuery.isEmpty else {
            findFeedback = ""
            return
        }
        guard let match = TextSearch.next(
            in: editor.string, query: findQuery, selection: editor.selectedRange(),
            forward: forward, matchCase: matchCase
        ) else {
            findFeedback = "No matches"
            if findMode == nil { showFind(.find); findFeedback = "No matches" }
            return
        }
        editor.setSelectedRange(match)
        editor.scrollRangeToVisible(match)
        findFeedback = ""
    }

    func replaceMatch() {
        guard let editor = activeTab?.editor, !findQuery.isEmpty else { return }
        editor.unmarkText()
        let selection = editor.selectedRange()
        guard TextSearch.exactMatch(
            in: editor.string, query: findQuery, selection: selection, matchCase: matchCase
        ) else {
            find(forward: true)
            return
        }
        editor.breakUndoCoalescing()
        editor.insertText(TextFile.normalize(replacement), replacementRange: selection)
        editor.breakUndoCoalescing()
        find(forward: true)
        activeTab?.focus()
    }

    func replaceAll() {
        guard let editor = activeTab?.editor, !findQuery.isEmpty else { return }
        editor.unmarkText()
        let result = TextSearch.replacingAll(
            in: editor.string, query: findQuery, replacement: TextFile.normalize(replacement), matchCase: matchCase
        )
        guard result.count > 0 else { findFeedback = "No matches"; return }
        editor.breakUndoCoalescing()
        editor.insertText(result.text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        editor.breakUndoCoalescing()
        findFeedback = result.count == 1 ? "1 match replaced" : "\(result.count) matches replaced"
        activeTab?.focus()
    }
}
