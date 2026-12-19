import SwiftUI
import UniformTypeIdentifiers

struct ShortcutEditor: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let id: Shortcut.ID
    @State private var confirmDelete = false

    private var shortcut: Binding<Shortcut> {
        Binding(
            get: { store.binding(for: id) ?? Shortcut(name: "", kind: .openApp) },
            set: { store.update($0) }
        )
    }

    /// "form" or "code": the grouped form, or the terminal style editor.
    @AppStorage("editorStyle") private var style = "form"

    var body: some View {
        Group {
            if style == "code" {
                TerminalEditor(id: id)
                    .navigationTitle(shortcut.wrappedValue.name.isEmpty ? "Untitled" : shortcut.wrappedValue.name)
                    .navigationSubtitle(shortcut.wrappedValue.group)
            } else {
                form
            }
        }
        .toolbar {
            ToolbarItem {
                Picker("Editor", selection: $style) {
                    Label("Form", systemImage: "list.bullet.rectangle").tag("form")
                    Label("Code", systemImage: "chevron.left.forwardslash.chevron.right").tag("code")
                }
                .pickerStyle(.segmented)
                .help("Edit as a form, or as the shell function itself")
            }
            ToolbarItem {
                let s = shortcut.wrappedValue
                Button { Runner.run(s, store: store) } label: {
                    Label("Try in \(TerminalApp.current.title)", systemImage: "play.fill")
                        .labelStyle(.titleAndIcon)
                }
                .help(runHelp(s))
                .disabled(ShellGenerator.validate(s, among: store.shortcuts).isError)
            }
        }
        .confirmationDialog("Delete “\(shortcut.wrappedValue.name)”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.delete(id, undoManager: undoManager) }
        }
    }

    private var form: some View {
        let s = shortcut.wrappedValue
        let validation = ShellGenerator.validate(s, among: store.shortcuts)

        return Form {
            Section {
                header(s)
                if let message = validation.message {
                    Label(message, systemImage: validation.isError ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(validation.isError ? .red : .orange)
                        .font(.callout)
                }
            }

            Section("Type") {
                KindSwitch(kind: shortcut.kind)
            }

            Section(s.kind == .openApp ? "App" : s.kind == .goToFolder ? "Folder" : "Command") {
                switch s.kind {
                case .openApp: appSection
                case .goToFolder: folderSection
                case .command: commandSection
                }
            }

            Section("Details") {
                TextField("Name", text: shortcut.name, prompt: Text("name"))
                    .font(.system(.body, design: .monospaced))
                TextField("Note", text: shortcut.note, prompt: Text("What it does, shown as a comment"))
                groupPicker(s)
                Toggle("Show in Shortcuts app and Spotlight", isOn: shortcut.inShortcutsApp)
                    .help("Lets the Shortcuts app, Spotlight and Siri run it")
            }

            Section {
                HStack(alignment: .top) {
                    Text(ShellGenerator.function(for: s))
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CopyButton(text: ShellGenerator.function(for: s)).buttonStyle(.borderless)
                }
            } header: {
                HStack {
                    Text("Generated code")
                    Spacer()
                    codeCheck(validation)
                }
            }

            Section {
                HStack {
                    Button("Duplicate") { store.duplicate(id) }
                    Spacer()
                    Button("Delete…", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(s.name.isEmpty ? "Untitled" : s.name)
        .navigationSubtitle(s.group)
    }

    /// The tile, the name, how to type it, and the On switch.
    private func header(_ s: Shortcut) -> some View {
        HStack(alignment: .center, spacing: 14) {
            ShortcutIcon(shortcut: s, size: 48)
            VStack(alignment: .leading, spacing: 6) {
                Text(s.name.isEmpty ? "untitled" : s.name)
                    .font(.system(size: 22, weight: .semibold, design: .monospaced))
                HStack(spacing: 6) {
                    Text("Usage").foregroundStyle(.secondary)
                    ForEach(usages(s), id: \.self) { usage in
                        Text(usage)
                            .font(.system(.caption, design: .monospaced))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                .font(.caption)
            }
            Spacer()
            HStack(spacing: 8) {
                Text(s.isEnabled ? "On" : "Off").foregroundStyle(.secondary)
                Toggle("On", isOn: shortcut.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .fixedSize()
            .help(s.isEnabled ? "In your terminal" : "Turned off, not in your terminal")
        }
        .padding(.vertical, 4)
    }

    private func groupPicker(_ s: Shortcut) -> some View {
        Picker("Group", selection: Binding(
            get: { s.group },
            set: { value in
                if value == Self.newGroupTag { store.groupSheet = GroupSheetRequest(moving: id) } else { store.setGroup(value, for: id) }
            })) {
            Text("No Group").tag("")
            ForEach(store.groups, id: \.self) { group in
                Label { Text(group) } icon: { Image(nsImage: store.color(ofGroup: group).dot) }
                    .tag(group)
            }
            Divider()
            Text("New Group…").tag(Self.newGroupTag)
        }
    }

    private static let newGroupTag = "\u{0}new"

    /// "✓ Checked in zsh, bash and fish", or what's wrong.
    @ViewBuilder private func codeCheck(_ validation: ValidationResult) -> some View {
        switch validation {
        case .ok:
            let shells = ShellKind.allCases.filter { store.connectedShells.contains($0) }.map(\.title)
            Label("Checked in \((shells.isEmpty ? ["zsh", "bash"] : shells).formatted(.list(type: .and)))",
                  systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.caption)
        case .warning:
            Label("Check the warning above", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).font(.caption)
        case .error:
            Label("Not in your terminal until it's fixed", systemImage: "xmark.circle.fill")
                .foregroundStyle(.red).font(.caption)
        }
    }

    /// How to type it: "vscode", "vscode path/to/file".
    private func usages(_ s: Shortcut) -> [String] {
        let name = s.name.isEmpty ? "…" : s.name
        let args = Self.arguments(of: s)
        switch s.kind {
        case .openApp: return s.defaultToCurrentFolder ? [name, "\(name) path/to/file"] : ["\(name) path/to/file"]
        case .goToFolder: return [name]
        case .command: return [([name] + args).joined(separator: " ")]
        }
    }

    /// What you type after the name, read from the command. Named by position, because the command
    /// doesn't say what an argument means. In brackets when it's optional.
    static func arguments(of s: Shortcut) -> [String] {
        switch s.kind {
        case .openApp: return s.defaultToCurrentFolder ? ["[file]"] : ["file"]
        case .goToFolder: return []
        case .command:
            let c = s.command
            if c.contains("$@") || c.contains("$*") { return ["words…"] }
            let numbers = (1...9).filter { c.contains("$\($0)") || c.contains("${\($0)") }
            return numbers.map { n in c.contains("${\(n):-") ? "[\(Self.ordinal(n))]" : Self.ordinal(n) }
        }
    }

    private static func ordinal(_ n: Int) -> String {
        ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth"][n - 1]
    }

    // MARK: - Sections

    @ViewBuilder private var appSection: some View {
        let s = shortcut.wrappedValue
        LabeledContent("Application") {
            HStack {
                if !s.appPath.isEmpty {
                    Text(s.appName).fontWeight(.medium)
                }
                Menu("Choose") {
                    let installed = AppFinder.installedSuggestions()
                    if !installed.isEmpty {
                        Section("Installed editors & tools") {
                            ForEach(installed, id: \.path) { app in
                                Button {
                                    pickApp(app.path)
                                } label: {
                                    Label {
                                        Text(app.name)
                                    } icon: {
                                        Image(nsImage: smallIcon(app.path))
                                    }
                                }
                            }
                        }
                        Divider()
                    }
                    Button("Other App…") { chooseApp() }
                }
                .fixedSize()
            }
        }
        if !s.appPath.isEmpty {
            LabeledContent("Path") {
                Text((s.appPath as NSString).abbreviatingWithTildeInPath)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        Toggle("Open the current folder when used without arguments", isOn: shortcut.defaultToCurrentFolder)
    }

    @ViewBuilder private var folderSection: some View {
        let s = shortcut.wrappedValue
        LabeledContent("Folder") {
            HStack {
                TextField("Folder", text: shortcut.folderPath, prompt: Text("~/Projects/my-app"))
                    .labelsHidden()
                    .font(.system(.body, design: .monospaced))
                Button("Choose…") { chooseFolder() }
            }
        }
        Picker("When you type it", selection: shortcut.folderAction) {
            ForEach(FolderAction.allCases) { Text($0.title).tag($0) }
        }
        if !s.folderPath.isEmpty {
            let expanded = (s.folderPath as NSString).expandingTildeInPath
            var isDir: ObjCBool = false
            if !FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) || !isDir.boolValue {
                Label("This folder doesn't exist.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder private var commandSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEditor(text: shortcut.command)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 110)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
            HStack(spacing: 6) {
                Text("Insert:").foregroundStyle(.secondary)
                ForEach([("$1", "first word"), ("\"$@\"", "all words"), ("${1:-8000}", "with default")], id: \.0) { code, meaning in
                    Button {
                        shortcut.wrappedValue.command += code
                    } label: {
                        HStack(spacing: 4) {
                            Text(code).font(.system(.caption, design: .monospaced))
                            Text(meaning).foregroundStyle(.secondary)
                        }
                        .fixedSize()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Adds \(code) at the end of the command")
                }
            }
            .font(.caption)
        }
    }

    // MARK: - Helpers

    private func runHelp(_ s: Shortcut) -> String {
        switch s.kind {
        case .openApp: "Open \(s.appName.isEmpty ? "the app" : s.appName)"
        case .goToFolder: switch s.folderAction {
            case .terminal: "Open this folder in \(TerminalApp.current.title)"
            case .finder: "Open this folder in Finder"
            case .both: "Open this folder in \(TerminalApp.current.title) and Finder"
            }
        case .command: "Run in a new \(TerminalApp.current.title) window"
        }
    }

    private func usageExample(_ s: Shortcut) -> String {
        let name = s.name.isEmpty ? "…" : s.name
        switch s.kind {
        case .openApp: return s.defaultToCurrentFolder ? "\(name)  or  \(name) path/to/file" : "\(name) path/to/file"
        case .goToFolder, .command: return name
        }
    }

    private func smallIcon(_ path: String) -> NSImage {
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    private func pickApp(_ path: String) {
        var s = shortcut.wrappedValue
        let previousDefaultName = s.appName.lowercased().replacingOccurrences(of: " ", with: "")
        s.appPath = path
        // Suggest a name if the user hasn't picked one yet.
        if s.name.hasPrefix("shortcut") || s.name.isEmpty || s.name == previousDefaultName {
            let suggestion = s.appName.lowercased().replacingOccurrences(of: " ", with: "")
            if !store.shortcuts.contains(where: { $0.id != s.id && $0.name == suggestion }) {
                s.name = suggestion
            }
        }
        shortcut.wrappedValue = s
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Choose App"
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { pickApp(url.path) }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose Folder"
        if panel.runModal() == .OK, let url = panel.url {
            var s = shortcut.wrappedValue
            let previousSuggestion = Catalog.commandName(for: (s.folderPath as NSString).lastPathComponent)
            s.folderPath = (url.path as NSString).abbreviatingWithTildeInPath
            // Suggest a name from the folder if the user hasn't picked one yet.
            if s.name.hasPrefix("shortcut") || s.name.isEmpty || s.name == previousSuggestion {
                let suggestion = Catalog.commandName(for: url.lastPathComponent)
                if !suggestion.isEmpty, !store.shortcuts.contains(where: { $0.id != s.id && $0.name == suggestion }) {
                    s.name = suggestion
                }
            }
            shortcut.wrappedValue = s
        }
    }
}

/// The three kinds as one full width switch, each with its icon.
struct KindSwitch: View {
    @Binding var kind: ShortcutKind

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ShortcutKind.allCases) { k in
                Button {
                    kind = k
                } label: {
                    Label(k.title, systemImage: k.symbol)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(kind == k ? Color.primary.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(kind == k ? .primary : .secondary)
                .accessibilityAddTraits(kind == k ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
    }
}
