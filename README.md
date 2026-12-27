# MacNotebook

A native macOS plain-text editor with a Windows 11 Notepad-inspired workspace.
Use tabs to keep files together; find and replace within the active tab; and
adjust the editor font, word wrap, and appearance in Settings.

## Build and test

Open `MacNotebook.xcodeproj` in Xcode 16 or newer, select the shared MacNotebook
scheme, and run on My Mac. The app targets macOS 14 and later.

```sh
xcodebuild -project MacNotebook.xcodeproj -scheme MacNotebook -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project MacNotebook.xcodeproj -scheme MacNotebook -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

MacNotebook edits UTF-8 files, with or without a BOM, and preserves uniform LF
or CRLF line endings. Save As can keep your edits in a different file if the
original changed on disk.
