import SwiftUI
import UniformTypeIdentifiers

struct ShortcutEditor: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let id: Shortcut.ID
    @State private var confirmDelete = false
    @AppStorage("showInspector") private var showInspector = true

    private var shortcut: Binding<Shortcut> {
        Binding(
            get: { store.binding(for: id) ?? Shortcut(name: "", kind: .openApp) },
            set: { store.update($0) }
        )
    }

    var body: some View {
        let s = shortcut.wrappedValue
        let validation = ShellGenerator.validate(s, among: store.shortcuts)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(s)

                Picker("Kind", selection: shortcut.kind) {
                    ForEach(ShortcutKind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()

                sentence(s)

                switch s.kind {
                case .openApp: appSection
                case .goToFolder: folderSection
                case .command: commandSection
                }

                if let message = validation.message {
                    Label(message, systemImage: validation.isError ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(validation.isError ? .red : .orange)
                        .font(.callout)
                }
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .inspector(isPresented: $showInspector) {
            ShortcutInspector(id: id, confirmDelete: $confirmDelete)
                .inspectorColumnWidth(min: 240, ideal: 270, max: 340)
        }
        .toolbar {
            ToolbarItem {
                Button { Runner.run(s, store: store) } label: {
                    Label("Run", systemImage: "play.fill")
                }
                .help(runHelp(s))
                .disabled(validation.isError)
            }
            ToolbarItem {
                Button { showInspector.toggle() } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
                .help(showInspector ? "Hide the inspector" : "Show the inspector")
            }
        }
        .navigationTitle(s.name.isEmpty ? "Untitled" : s.name)
        .confirmationDialog("Delete “\(s.name)”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.delete(id, undoManager: undoManager) }
        }
    }

    /// The tile, the name and the on/off switch, on the group's color.
    private func header(_ s: Shortcut) -> some View {
        let tint = s.group.isEmpty ? s.kind.color : store.color(ofGroup: s.group).color
        return HStack(alignment: .center, spacing: 14) {
            ShortcutIcon(shortcut: s, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                TextField("Command name", text: shortcut.name, prompt: Text("name"))
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .font(.system(size: 24, weight: .semibold, design: .monospaced))
                Text(s.note.isEmpty ? s.subtitle : s.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Toggle("Enabled", isOn: shortcut.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .help(s.isEnabled ? "Enabled" : "Disabled")
        }
        .padding(16)
        .background(
            LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tint.opacity(0.35)))
    }

    /// "When I type serve port, run this:", with what you type as chips.
    private func sentence(_ s: Shortcut) -> some View {
        HStack(spacing: 8) {
            Text("When I type")
            chip(s.name.isEmpty ? "…" : s.name, strong: true)
            ForEach(Self.arguments(of: s), id: \.self) { chip($0, strong: false) }
            Text(s.kind == .command ? ", run this:" : s.kind == .goToFolder ? ", go to:" : ", open it in:")
                .padding(.leading, -6)
        }
        .font(.title3)
    }

    private func chip(_ text: String, strong: Bool) -> some View {
        Text(text)
            .font(.system(.title3, design: .monospaced).weight(strong ? .semibold : .regular))
            .foregroundStyle(strong ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(strong ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 6))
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
