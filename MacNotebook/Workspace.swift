import AppKit
import SwiftUI

@MainActor
final class EditorView: NSTextView {
    override var undoManager: UndoManager? { history }
    private let history = UndoManager()
}

@MainActor
final class EditorScrollView: NSScrollView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let editor = self.documentView as? NSTextView else { return }
            self.window?.makeFirstResponder(editor)
        }
    }

    override func layout() {
        super.layout()
        guard let editor = documentView as? NSTextView else { return }
        let viewport = contentSize
        if editor.minSize != viewport { editor.minSize = viewport }
        let size = NSSize(
            width: editor.isHorizontallyResizable ? max(viewport.width, editor.frame.width) : viewport.width,
            height: max(viewport.height, editor.frame.height)
        )
        if editor.frame.size != size { editor.setFrameSize(size) }
    }
}

@MainActor
final class EditorTab: NSObject, NSTextViewDelegate, Identifiable {
    nonisolated let id: UUID
    let editor = EditorView(frame: .zero)
    let scroll = EditorScrollView()
    var onChange: (() -> Void)?
    var onTextChange: (() -> Void)?
    var fileURL: URL?
    var savedText = ""
    var format = TextFile.Format()
    var diskBytes: Data?
    var recoveryOrder: UInt64 = 0
    var recoverySource: RecoveryRecord.Source?
    var recoveredName: String?

    var title: String {
        if let recoveredName { return "Recovered: \(recoveredName)" }
        return fileURL?.lastPathComponent ?? "Untitled"
    }
    var isDirty: Bool { recoveredName != nil || !editor.string.utf8.elementsEqual(savedText.utf8) }

    init(id: UUID = UUID()) {
        self.id = id
        super.init()
        editor.delegate = self
        editor.isRichText = false
        editor.importsGraphics = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.textContainerInset = NSSize(width: 12, height: 10)
        editor.setAccessibilityIdentifier("document-editor")
        editor.minSize = .zero
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = editor
    }

    func textDidChange(_ notification: Notification) { onTextChange?() }
    func textViewDidChangeSelection(_ notification: Notification) { onChange?() }

    func apply(_ preferences: EditorPreferences) {
        editor.font = preferences.font
        editor.isHorizontallyResizable = !preferences.wrap
        editor.textContainer?.widthTracksTextView = preferences.wrap
        editor.autoresizingMask = preferences.wrap ? [.width] : []
        editor.textContainer?.containerSize = NSSize(
            width: preferences.wrap ? max(scroll.contentSize.width, 1) : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        if preferences.wrap { editor.setFrameSize(NSSize(width: scroll.contentSize.width, height: editor.frame.height)) }
        scroll.hasHorizontalScroller = !preferences.wrap
    }

    func focus() {
        editor.window?.makeFirstResponder(editor)
    }
}

@MainActor
final class Workspace: ObservableObject {
    @Published private(set) var tabs: [EditorTab] = []
    @Published private(set) var selectedID: UUID?
    @Published var findMode: FindMode?
    @Published var findQuery = ""
    @Published var replacement = ""
    @Published var matchCase = false
    @Published var findFeedback = ""
    @Published var findFocus = 0
    @Published var recoveryReadFailed = false
    @Published var recoveryIssues: [UUID: RecoveryIssue] = [:]

    let preferences = EditorPreferences()
    let recoveryStore: RecoveryStore?
    var recoveryRecordIDs: Set<UUID> = []
    private var nextRecoveryOrder: UInt64 = 0
    var activeTab: EditorTab? { tabs.first { $0.id == selectedID } }

    init(recoveryStore: RecoveryStore? = nil) {
        self.recoveryStore = recoveryStore
        restoreRecovery()
        if let first = tabs.first {
            select(first)
        } else {
            newTab()
        }
    }

    func newTab() {
        add(EditorTab())
    }

    func add(_ tab: EditorTab, restoringOrder: UInt64? = nil) {
        tab.recoveryOrder = restoringOrder ?? nextRecoveryOrder
        nextRecoveryOrder = max(nextRecoveryOrder, tab.recoveryOrder + 1)
        tab.apply(preferences)
        tab.onChange = { [weak self] in self?.objectWillChange.send() }
        tab.onTextChange = { [weak self, weak tab] in
            guard let self, let tab else { return }
            self.recordEdit(to: tab)
            self.objectWillChange.send()
        }
        tabs.append(tab)
        if restoringOrder == nil { select(tab) }
    }

    func select(_ tab: EditorTab) {
        selectedID = tab.id
        findFeedback = ""
        tab.focus()
    }

    func close(_ tab: EditorTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }), confirmClose(tab) else { return }
        clearRecovery(for: tab.id)
        tabs.remove(at: index)
        if tabs.isEmpty {
            newTab()
        } else if selectedID == tab.id {
            select(tabs[min(index, tabs.count - 1)])
        }
    }

    func reset() {
        tabs.removeAll()
        findMode = nil
        findQuery = ""
        replacement = ""
        newTab()
    }

    func refreshPresentation() {
        tabs.forEach { $0.apply(preferences) }
        objectWillChange.send()
    }
}

@MainActor
struct NativeEditor: NSViewRepresentable {
    let tab: EditorTab

    func makeNSView(context: Context) -> NSScrollView {
        tab.scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {}
}
