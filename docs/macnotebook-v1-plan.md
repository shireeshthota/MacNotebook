# MacNotebook v1 implementation plan

## Summary

Build a native Swift and SwiftUI plain-text editor for macOS 14 and later. Use the Windows 11 Notepad layout for the workspace, and keep macOS conventions for the menu bar, window controls, file dialogs, and keyboard shortcuts. The repository currently contains only a README and MIT license. This plan adds no app code. Start implementation only after the requester approves this revision.

## Product behavior

1. Open one workspace window with a blank `Untitled` tab. Show a top tab strip with an add button, distinct active and inactive tabs, a close button, and a dirty indicator. Each tab retains its own content, selection, scroll position, and undo history while open. Close the active tab into its nearest neighbor. Leave a fresh blank tab when the last tab closes.
2. Open a local plain-text file into a tab using the system open dialog. Opening an already-open file selects its existing tab. Save writes the active tab's file; untitled tabs use the system save dialog. Save As writes to a new path and makes it the active tab's file. Do not overwrite a path already open in another tab. If the file changed or disappeared on disk since open or save, keep the edit and offer Save As instead of silently overwriting.
3. Open valid UTF-8, with or without a BOM. Preserve the BOM and uniform LF or CRLF on save, including the presence or absence of the final newline. New files use UTF-8 without BOM and LF. Reject invalid UTF-8, NUL bytes, and mixed or bare-CR line endings with an error. Do not rewrite any rejected file.
4. On close or quit, handle each dirty tab with Save, Discard, and Cancel. A cancelled or failed save must retain the tab and its edits. If the user cancels a window close or quit, keep the workspace open and do not discard tabs that have not been saved.
5. Show an inline find bar with Next, Previous, a case-sensitive toggle, and an expandable Replace row. Search literal text in the active tab only. Wrap once at the document boundary. Highlight and scroll to the selected match. Show an inline no-match message. Replace the current match or all nonoverlapping matches; Undo restores a Replace All in one step. Do not change content for an empty query.
6. Use native Unicode input, selection, plain-text paste, and multi-level Undo and Redo. Provide menu commands for New Tab (`⌘T`, with `⌘N` also opening a tab), Open (`⌘O`), Save (`⌘S`), Save As (`⇧⌘S`), Close Tab (`⌘W`), Find (`⌘F`), Find Next (`⌘G`), Find Previous (`⇧⌘G`), Undo (`⌘Z`), and Redo (`⇧⌘Z`). Preserve native Cut, Copy, Paste, and Select All.
7. Show a bottom status bar with the caret's one-based logical line and column. Count columns as Swift `Character` values rather than UTF-16 code units. Word Wrap changes only the display. Settings offer font family, style, size, and System, Light, or Dark appearance. Keep settings across relaunch; do not store font or appearance data in text files.

Use Microsoft's [Windows 11 Notepad redesign](https://blogs.windows.com/windows-insider/2021/12/07/redesigned-notepad-for-windows-11-begins-rolling-out-to-windows-insiders/) and [tab layout](https://blogs.windows.com/windows-insider/2023/01/19/tabs-in-notepad-begins-rolling-out-to-windows-insiders/) as references for the approved modern layout. Compare the tab strip, editor, search bar, status bar, and both appearances. Use system colors and a native window instead of reproducing Mica or Windows window controls. Give icon buttons accessible names and include keyboard focus on the tab strip, editor, find controls, and settings.

## Architecture

- **Project:** Commit a native Xcode project and shared `MacNotebook` scheme. Keep the app, unit tests, and UI tests in `MacNotebook/`, `MacNotebookTests/`, and `MacNotebookUITests/`. Use SwiftUI, AppKit, Foundation, and XCTest without third-party runtime dependencies.
- **Workspace:** SwiftUI renders the strip, status bar, find controls, and Settings. A main-actor workspace owns tab IDs and selection. Each open tab owns its editor session and file baseline. Route document commands to the selected session; allow ordinary text commands to follow the first responder. Route tab close, native window close, and app termination through the same unsaved-changes policy.
- **Editor:** Host an `NSTextView` in an `NSScrollView` via `NSViewRepresentable`. Keep a live text view and an `UndoManager` for each open session. Preserve the responder, selection, scroll and marked text rather than replacing the text view on edits. Take save and find snapshots from the live buffer. Disable rich text and automatic text substitutions; apply font preferences to display only.
- **File I/O:** Keep UTF-8 decoding, BOM and newline detection, and byte serialization separate from UI. Normalize supported line endings to LF in memory. Use system file panels and coordinated, atomic local writes; compare the saved baseline with disk before replacing an existing file. Update path, saved snapshot, and clean state only after a successful write. Recompute the dirty state against the saved text on undo/redo. Present errors without discarding the edit.
- **Search and status:** Keep search range calculation and logical position calculation testable without UI. Use UTF-16 offsets at the AppKit boundary and convert them to valid string ranges before editing. Apply replacements through the editor so undo grouping and selection stay consistent. Persist only display preferences with `UserDefaults`.

## Decisions and assumptions

- Use SwiftUI for the workspace and AppKit for text editing. A pure `TextEditor` would reduce bridging, but makes native selection, editing commands, and per-tab undo harder to control. A document window for each file would give standard file lifecycle behavior, but would not provide the requested tab strip inside one window.
- Preserve a single workspace window and use literal search. Defer multi-window tab transfer, drag reorder, regex, and session restore. Keep mixed/newline legacy inputs outside the supported write path rather than silently changing their bytes. Support the agreed Notepad layout and plain-text workflows, not every Windows feature.
- Defer legacy encodings, rich text and Markdown rendering, AI features, crash recovery, distribution and signing. Do not change the repository license. Use no Microsoft branding or bundled fonts.
- Use incremental milestone commits on the draft plan PR once approved. Keep the plan and app changes together for review; the access-probe draft is unrelated and must not be merged.

## Milestones and acceptance checks

| Milestone | Deliverable | Acceptance checks |
| --- | --- | --- |
| 1. App foundation | Xcode project, shared scheme, SwiftUI shell, editor bridge, tabs, and macOS CI | Build and launch a native workspace. `testTabsKeepTextAndUndoIndependent` edits two tabs, switches between them, and verifies Undo only changes the active tab. |
| 2. File lifecycle | Open, Save, Save As, dirty state, safe close/quit, and file error handling | `testSupportedTextByteRoundTrips` verifies Unicode, optional BOM, LF/CRLF, and final newline fixtures. `testRejectedTextDoesNotWrite` checks malformed or unsupported input. `testExternalFileChangePreservesDiskAndEditor` checks conflict handling. `testDirtyTabCloseCancelAndSave` exercises the native alert and save flow. `testQuitCancelKeepsDirtyTabs` checks termination cancellation. |
| 3. Editing tools and appearance | Find and Replace, shortcuts, status, word wrap, font controls, and appearance | `testFindWrapsAndHonorsCase` covers both directions and wrap. `testReplaceAllCanBeUndone` uses Unicode and checks the one-step undo. `testStatusUsesLogicalLinesAndGraphemes` covers emoji and wrapped display lines. `testAppearanceAndFontSettingsSurviveRelaunch` verifies settings persistence without changing file bytes. |
| 4. Verification and review | Final macOS checks and visual evidence on the implementation PR | Record the real app on a Mac: open two files, edit and switch tabs, find/replace, undo/redo, save, and cancel a dirty close. Capture the tab strip, find controls, status bar, and editor in both light and dark, plus font settings. Check VoiceOver names and keyboard focus, Cmd shortcuts, and IME composition in the editor. |

Run these checks on macOS from the repository root with Xcode, and mirror them in GitHub Actions:

```sh
xcodebuild -project MacNotebook.xcodeproj -scheme MacNotebook -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project MacNotebook.xcodeproj -scheme MacNotebook -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

Set `MACOSX_DEPLOYMENT_TARGET` to `14.0`. Verify launch on macOS 14 before claiming minimum-version runtime support. The current Factory runner inventory exposes Linux only; the workflow can verify build and tests, but a Mac session is still required for the native visual checks. If no session is available, leave visual verification outstanding and report the blocker instead of treating CI or a mockup as proof.
