import SwiftUI

@MainActor
struct WorkspaceView: View {
    @ObservedObject var workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            Divider()
            recoveryWarnings
            if let mode = workspace.findMode {
                FindBar(workspace: workspace, mode: mode)
                Divider()
            }
            if let tab = workspace.activeTab {
                NativeEditor(tab: tab)
                    .id(tab.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                status(for: tab)
            }
        }
        .frame(minWidth: 520, minHeight: 280)
    }

    private var recoveryWarnings: some View {
        VStack(alignment: .leading, spacing: 4) {
            if workspace.recoveryReadFailed {
                recoveryWarning("MacNotebook could not read some recovery data.")
            }
            if workspace.recoveryIssues.values.contains(.write) {
                recoveryWarning("MacNotebook could not record the latest edits for recovery. Save your work to keep it.")
            }
            if workspace.recoveryIssues.values.contains(.remove) {
                recoveryWarning("MacNotebook could not remove some recovery data. An old draft may reopen.")
            }
        }
    }

    private func recoveryWarning(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(.bar)
    }

    private var tabStrip: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal) {
                ScrollViewReader { scroll in
                    HStack(spacing: 4) {
                        ForEach(workspace.tabs) { tab in
                            tabItem(tab).id(tab.id)
                        }
                    }
                    .onChange(of: workspace.selectedID) { _, selected in
                        if let selected { scroll.scrollTo(selected, anchor: .trailing) }
                    }
                }
            }
            .scrollIndicators(.hidden)

            Button(action: workspace.newTab) {
                Image(systemName: "plus").frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("New tab")
            .help("New tab (⌘T)")
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .background(.bar)
    }

    private func tabItem(_ tab: EditorTab) -> some View {
        let selected = tab.id == workspace.selectedID
        return HStack(spacing: 6) {
            Button { workspace.select(tab) } label: {
                HStack(spacing: 6) {
                    Text(tab.title).lineLimit(1)
                    if tab.isDirty {
                        Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                    }
                }
                .frame(minWidth: 48, maxWidth: 155, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("file-tab")
            .accessibilityValue(tab.isDirty ? "Unsaved changes" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(tab.title)

            Button { workspace.close(tab) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                    .frame(width: 18, height: 20)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close \(tab.title)")
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(
            selected ? Color(nsColor: .textBackgroundColor) : Color(nsColor: .controlBackgroundColor).opacity(0.55),
            in: UnevenRoundedRectangle(topLeadingRadius: 7, topTrailingRadius: 7)
        )
    }

    private func status(for tab: EditorTab) -> some View {
        let caret = CaretPosition(text: tab.editor.string, utf16Offset: tab.editor.selectedRange().location)
        return HStack {
            Text("Ln \(caret.line), Col \(caret.column)")
                .monospacedDigit()
                .accessibilityIdentifier("caret-position")
            Spacer()
            Text(tab.format.newlines == .lf ? "LF" : "CRLF")
            Divider().frame(height: 12)
            Text(tab.format.bom ? "UTF-8 BOM" : "UTF-8")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 25)
        .background(.bar)
    }
}

@MainActor
private struct FindBar: View {
    @ObservedObject var workspace: Workspace
    let mode: FindMode
    @FocusState private var queryFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                TextField("Find", text: $workspace.findQuery)
                    .accessibilityIdentifier("find-query")
                    .focused($queryFocused)
                    .onSubmit { workspace.find(forward: true) }
                    .onChange(of: workspace.findQuery) { _, _ in workspace.findFeedback = "" }
                Button { workspace.find(forward: false) } label: { Image(systemName: "chevron.up") }
                    .help("Previous match").accessibilityLabel("Previous match")
                Button { workspace.find(forward: true) } label: { Image(systemName: "chevron.down") }
                    .help("Next match").accessibilityLabel("Next match")
                Toggle("Match case", isOn: $workspace.matchCase)
                    .onChange(of: workspace.matchCase) { _, _ in workspace.findFeedback = "" }
                Button(mode == .replace ? "Hide Replace" : "Show Replace") {
                    workspace.findMode = mode == .replace ? .find : .replace
                }
                Button(action: workspace.dismissFind) { Image(systemName: "xmark") }
                    .accessibilityLabel("Close find bar")
            }
            if mode == .replace {
                HStack {
                    TextField("Replace with", text: $workspace.replacement)
                        .accessibilityIdentifier("replace-query")
                        .onSubmit(workspace.replaceMatch)
                    Button("Replace", action: workspace.replaceMatch).disabled(workspace.findQuery.isEmpty)
                    Button("Replace All", action: workspace.replaceAll).disabled(workspace.findQuery.isEmpty)
                }
            }
            if !workspace.findFeedback.isEmpty {
                Text(workspace.findFeedback).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(.bar)
        .onAppear { queryFocused = true }
        .onChange(of: workspace.findFocus) { _, _ in queryFocused = true }
        .onExitCommand(perform: workspace.dismissFind)
    }
}

@MainActor
struct SettingsView: View {
    @ObservedObject var preferences: EditorPreferences

    var body: some View {
        Form {
            Picker("Appearance", selection: $preferences.appearance) {
                ForEach(EditorAppearance.allCases) { appearance in
                    Text(appearance.rawValue).tag(appearance)
                }
            }
            .accessibilityIdentifier("appearance")

            Picker("Font family", selection: Binding(
                get: { preferences.fontFamily }, set: preferences.selectFamily
            )) {
                ForEach(preferences.families, id: \.self) { Text($0).tag($0) }
            }
            Picker("Font style", selection: $preferences.fontName) {
                ForEach(preferences.faces) { Text($0.name).tag($0.id) }
            }
            Stepper(value: $preferences.fontSize, in: 8...72) {
                Text("Font size: \(Int(preferences.fontSize)) pt")
            }
            .accessibilityIdentifier("font-size")
            Toggle("Word Wrap", isOn: $preferences.wrap)
            Text("The quick brown fox jumps over the lazy dog.")
                .font(.custom(preferences.font.fontName, size: preferences.fontSize))
                .padding(.top, 8)
        }
        .padding(20)
        .frame(minWidth: 400, minHeight: 250)
    }
}
