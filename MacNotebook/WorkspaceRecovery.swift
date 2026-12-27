import AppKit
import CryptoKit

enum RecoveryIssue {
    case write, remove
}

extension EditorTab {
    func associateFile(_ url: URL, text: String, bytes: Data) {
        fileURL = url
        savedText = text
        diskBytes = bytes
        recoverySource = .init(url: url, baselineDigest: Data(SHA256.hash(data: bytes)))
        recoveredName = nil
    }
}

extension Workspace {
    func restoreRecovery() {
        guard let recoveryStore else { return }
        do {
            let result = try recoveryStore.load()
            recoveryReadFailed = result.skipped
            for record in result.records {
                recoveryRecordIDs.insert(record.id)
                restore(record)
            }
        } catch {
            recoveryReadFailed = true
        }
    }

    private func restore(_ record: RecoveryRecord) {
        let tab = EditorTab(id: record.id)
        tab.format = record.format
        tab.editor.string = record.text
        tab.recoveredName = record.recoveredName

        if let source = record.source {
            if let bytes = try? Data(contentsOf: source.url) {
                let matchesBaseline = Data(SHA256.hash(data: bytes)) == source.baselineDigest
                if matchesBaseline, let file = try? TextFile(bytes: bytes) {
                    tab.associateFile(source.url, text: file.text, bytes: bytes)
                } else if !matchesBaseline, (try? TextFile.encode(record.text, format: record.format)) == bytes {
                    clearRecovery(for: record.id)
                    return
                }
            }
            if tab.fileURL == nil {
                tab.recoveredName = source.url.lastPathComponent
            }
        }

        add(tab, restoringOrder: record.order)
    }

    func recordEdit(to tab: EditorTab) {
        guard let recoveryStore else { return }
        guard tab.isDirty else {
            clearRecovery(for: tab.id)
            return
        }
        recoveryRecordIDs.insert(tab.id)
        do {
            try recoveryStore.write(.init(
                id: tab.id, order: tab.recoveryOrder, text: tab.editor.string, format: tab.format,
                source: tab.recoverySource, recoveredName: tab.recoveredName
            ))
            if recoveryIssues[tab.id] != nil { recoveryIssues.removeValue(forKey: tab.id) }
        } catch {
            if recoveryIssues[tab.id] != .write { recoveryIssues[tab.id] = .write }
        }
    }

    func clearRecovery(for id: UUID) {
        guard let recoveryStore, recoveryRecordIDs.contains(id) else { return }
        do {
            try recoveryStore.remove(id)
            recoveryRecordIDs.remove(id)
            if recoveryIssues[id] != nil { recoveryIssues.removeValue(forKey: id) }
        } catch {
            if recoveryIssues[id] != .remove { recoveryIssues[id] = .remove }
        }
    }
}
