# Crash-safe session recovery

Tracks [#4](https://github.com/shireeshthota/MacNotebook/issues/4).

## Product behavior

1. On launch after an abrupt process exit, reopen only tabs with unsaved changes. Keep their previous relative order and select the first recovered tab. A new session with no recoverable changes starts with one empty untitled tab.
2. Recover each tab's latest recorded text independently. Include untitled tabs, unsaved deletions that leave an existing file's buffer empty, and file-backed tabs. Recovery restores text, not selection, scroll position, or undo history.
3. Never write to an original file on launch. If the original bytes still match the tab's save baseline, restore its file association and keep the tab dirty. An ordinary Save still checks that baseline before writing.
4. If the original changed, disappeared, or cannot be read, reopen the text in a separate tab labeled “Recovered: filename”. Keep its text format. Save must ask for a destination. The user can open or work with the current disk file separately.
5. Clear a tab's record after a successful Save or Save As, after an explicit discard takes effect, or when undo returns an ordinary tab to its saved text. Failed or canceled saves retain recovery. Canceling a window close or quit keeps any earlier tentative discards recoverable; successful saves during that sequence still take effect.
6. If recovery cannot write the latest edit, keep editing, keep the last good record, and show a non-modal warning that the latest edits may not be recoverable. If record removal fails, warn that the old draft may reopen. Do not report a successful file save as failed because recovery cleanup failed.

## Technical design

- Keep `Workspace` and the native `NSTextView`. In `Workspace.swift`, split text changes from selection changes. Persist an edit before returning from its text-change handler. Route typing, paste, undo, redo, and both `WorkspaceSearch.swift` replacement actions through that handler. Do not persist on selection-only changes or while assembling recovered tabs.
- Put the storage behind a Foundation-only `RecoveryStore` with an injectable directory for tests. Use a private directory under the current user's Application Support. Write a versioned snapshot per tab UUID, with a stable tab-order number, full editor text, optional original URL, text format, and an optional digest of the original on-disk bytes. Compute the digest once when establishing the original baseline, not on each edit. Do not log document contents. Do not use the original file path as a recovery filename.
- Replace each record atomically in the same directory. A terminated writer leaves either the previous record or the new one readable. Do not debounce edits or depend on a quit callback. Load records independently, order by tab-order number, and preserve identity and order on subsequent edits. A malformed or unsupported record must not prevent recovery of healthy siblings; leave unreadable records untouched and warn rather than deleting them.
- At launch, read and classify records before exposing the workspace. A matching original supplies the normal `savedText`, exact `diskBytes`, and format baseline. A detached copy has no writable original association and stays dirty even if its recovered text is empty. Preserve its detached status, source name, and format when writing its next record. Existing `TextFileWriter` remains the only writer to user files.
- In `WorkspaceFiles.swift`, remove the record after the user-file write succeeds or a discard is final. Single-tab close can finalize immediately. For window close and quit, collect discard decisions and apply them only when all prompts succeed. Clear ordinary tabs that become clean in the text-change handler. Do not remove records wholesale in `Workspace.reset()` or application shutdown.
- A crash can occur between a successful user-file write and recovery cleanup. Prefer retaining a draft to deleting uncertain data. When a file-backed record's text encodes to exactly the bytes already at its original URL, skip restoring that redundant record and attempt cleanup. Without conclusive evidence (for example, a Save As to an unknown destination), a stale draft may reopen, but startup must not write either file.

## Decisions and limits

- Use per-tab recovery records rather than migrating to native document autosave. This keeps explicit Save behavior and isolates tab failures. Full snapshots cost one write per text edit, but eliminate an intentional delay before persistence.
- Restore unsaved tabs only. Clean tab restoration would require a separate session index and may reopen files the user does not want.
- Detach a conflicted draft rather than making the user discover the conflict during Save. Keep editing on storage failure rather than blocking document changes.
- Cover abrupt termination of the MacNotebook process, not system power loss, multiple simultaneous instances writing one recovery directory, repair of corrupt records, or recovery of edits after storage has failed. Recovery data stays on the local Mac.

## Validation

- Add automated store tests for independent records, stable order on reload, deletion of one record, last-good retention after a failed replacement, and healthy sibling recovery when another record is unreadable.
- Add automated document lifecycle tests for clean-tab omission, restored dirty state (including empty text), unchanged-original association, changed or unavailable originals opening as detached copies, and no startup writes. Cover save/discard cleanup, cancel or failure retention, canceled multi-tab close, and the redundant-record check after a save/cleanup interruption.
- Add a macOS UI test that uses an isolated recovery directory, enters different text in at least two tabs, force-kills the application without running quit callbacks, then relaunches and verifies tab order and text. Include an untitled and a file-backed tab and confirm the original is unchanged.
- Run `xcodebuild -project MacNotebook.xcodeproj -scheme MacNotebook -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test` on macOS. Record the recovery PR's actual result. Capture native video of edit, abrupt termination, relaunch, and recovered tabs if a macOS graphical session is available; otherwise document the visual verification gap separately from CI results.
