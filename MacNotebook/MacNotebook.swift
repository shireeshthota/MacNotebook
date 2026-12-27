import AppKit
import SwiftUI

@main
enum MacNotebook {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = NotebookDelegate()
        application.setActivationPolicy(.regular)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class NotebookDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let workspace = Workspace(recoveryStore: .init(directory: NotebookDelegate.recoveryDirectory))
    private lazy var notebookWindow = window(
        title: "MacNotebook",
        content: WorkspaceView(workspace: workspace),
        size: NSSize(width: 820, height: 555)
    )
    private lazy var settingsWindow = window(
        title: "MacNotebook Settings",
        content: SettingsView(preferences: workspace.preferences),
        size: NSSize(width: 420, height: 265)
    )

    private static var recoveryDirectory: URL {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["MACNOTEBOOK_RECOVERY_DIRECTORY"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        #endif
        return URL.applicationSupportDirectory.appending(path: "MacNotebook/Recovery", directoryHint: .isDirectory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = menus()
        workspace.preferences.onChange = { [weak self] in self?.applyPreferences() }
        notebookWindow.delegate = self
        notebookWindow.minSize = NSSize(width: 520, height: 280)
        applyPreferences()
        showNotebook()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showNotebook()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace.confirmCloseAll() ? .terminateNow : .terminateCancel
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { workspace.confirmCloseAll() }

    func windowWillClose(_ notification: Notification) { workspace.reset() }

    private func applyPreferences() {
        NSApp.appearance = workspace.preferences.appearance.appKitAppearance
        workspace.refreshPresentation()
    }

    private func window<Content: View>(title: String, content: Content, size: NSSize) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content)
        window.center()
        return window
    }

    private func showNotebook() {
        notebookWindow.makeKeyAndOrderFront(nil)
        workspace.activeTab?.focus()
    }

    @objc private func settings() { settingsWindow.makeKeyAndOrderFront(nil) }
    @objc private func newTab() { showNotebook(); workspace.newTab() }
    @objc private func openFile() { showNotebook(); workspace.openFile() }
    @objc private func saveFile() { workspace.saveActive() }
    @objc private func saveAs() { workspace.saveActive(asNewFile: true) }
    @objc private func closeTab() {
        if settingsWindow.isKeyWindow {
            settingsWindow.close()
        } else if let tab = workspace.activeTab {
            workspace.close(tab)
        }
    }
    @objc private func showFind() { showNotebook(); workspace.showFind(.find) }
    @objc private func showReplace() { showNotebook(); workspace.showFind(.replace) }
    @objc private func findNext() { workspace.find(forward: true) }
    @objc private func findPrevious() { workspace.find(forward: false) }
    @objc private func toggleWrap() { workspace.preferences.wrap.toggle() }
    @objc private func undoEdit() { focusedUndoManager?.undo() }
    @objc private func redoEdit() { focusedUndoManager?.redo() }

    private var focusedUndoManager: UndoManager? {
        guard let window = NSApp.keyWindow else { return nil }
        if let fieldEditor = window.firstResponder as? NSTextView {
            return fieldEditor.undoManager
        }
        return window === notebookWindow ? workspace.activeTab?.editor.undoManager : nil
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undoEdit): focusedUndoManager?.canUndo == true
        case #selector(redoEdit): focusedUndoManager?.canRedo == true
        default: true
        }
    }

    private func menus() -> NSMenu {
        let main = NSMenu()
        let app = submenu("MacNotebook", in: main)
        app.addItem(command("Settings…", #selector(settings), ","))
        app.addItem(.separator())
        app.addItem(command("Quit MacNotebook", #selector(NSApplication.terminate(_:)), "q", target: NSApp))

        let file = submenu("File", in: main)
        file.addItem(command("New Tab", #selector(newTab), "t"))
        let alternateNew = command("New", #selector(newTab), "n")
        alternateNew.isHidden = true
        alternateNew.allowsKeyEquivalentWhenHidden = true
        file.addItem(alternateNew)
        file.addItem(command("Open…", #selector(openFile), "o"))
        file.addItem(command("Save", #selector(saveFile), "s"))
        file.addItem(command("Save As…", #selector(saveAs), "S"))
        file.addItem(command("Close Tab", #selector(closeTab), "w"))

        let edit = submenu("Edit", in: main)
        edit.addItem(command("Undo", #selector(undoEdit), "z"))
        edit.addItem(command("Redo", #selector(redoEdit), "Z"))
        for (title, action, key) in [
            ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
            ("Select All", "selectAll:", "a")
        ] {
            edit.addItem(command(title, NSSelectorFromString(action), key, target: nil))
        }
        edit.addItem(.separator())
        edit.addItem(command("Find…", #selector(showFind), "f"))
        edit.addItem(command("Find Next", #selector(findNext), "g"))
        edit.addItem(command("Find Previous", #selector(findPrevious), "G"))
        edit.addItem(command("Replace…", #selector(showReplace), ""))

        let view = submenu("View", in: main)
        view.addItem(command("Toggle Word Wrap", #selector(toggleWrap), ""))
        return main
    }

    private func submenu(_ title: String, in main: NSMenu) -> NSMenu {
        let item = NSMenuItem()
        let menu = NSMenu(title: title)
        main.addItem(item)
        main.setSubmenu(menu, for: item)
        return menu
    }

    private func command(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        command(title, action, key, target: self)
    }

    private func command(_ title: String, _ action: Selector, _ key: String, target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key.lowercased())
        item.keyEquivalentModifierMask = key == key.lowercased() ? [.command] : [.command, .shift]
        item.target = target
        return item
    }
}
