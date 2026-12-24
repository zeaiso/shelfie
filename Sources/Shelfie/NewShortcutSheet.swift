import SwiftUI
import UniformTypeIdentifiers

/// Makes a new shortcut: pick a kind first, the name is checked while you type,
/// and a small preview shows what happens. Nothing is added until Create.
struct NewShortcutSheet: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Shortcut(name: "", kind: .command)
    /// The last name Shelfie suggested, so a name the user typed is never replaced.
    @State private var suggested = ""
    @State private var makingGroup = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("New Shortcut").font(.title2.bold())
                Text("Pick what it does. You can change everything later.").foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                ForEach(ShortcutKind.allCases) { kind in
                    Button { draft.kind = kind } label: {
                        HStack(spacing: 8) {
                            SymbolTile(symbol: kind.symbol, color: kind.color, size: 22)
                            Text(kind.title)
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(draft.kind == kind ? kind.color.opacity(0.18) : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: Corner.radius))
                        .overlay(RoundedRectangle(cornerRadius: Corner.radius)
                            .stroke(draft.kind == kind ? kind.color : Color(nsColor: .separatorColor)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.kind == kind ? .isSelected : [])
                }
            }

            field("Name") {
                TextField("Name", text: $draft.name, prompt: Text(draft.kind.example))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .focused($nameFocused)
                nameCheck
            }

            switch draft.kind {
            case .openApp: appFields
            case .goToFolder: folderFields
            case .command: commandFields
            }

            field("Preview") { preview }

            // The sheet keeps one size for every kind, so switching doesn't make it jump.
            Spacer(minLength: 0)
            Divider()
            HStack {
                Text("Group").foregroundStyle(.secondary)
                Picker("Group", selection: Binding(
                    get: { draft.group },
                    set: { if $0 == "\u{0}new" { makingGroup = true } else { draft.group = $0 } })) {
                    Text("No Group").tag("")
                    ForEach(store.groups, id: \.self) { group in
                        Label { Text(group) } icon: { Image(nsImage: store.color(ofGroup: group).dot) }
                            .tag(group)
                    }
                    if !draft.group.isEmpty && !store.groups.contains(draft.group) { Text(draft.group).tag(draft.group) }
                    Divider()
                    Text("New Group…").tag("\u{0}new")
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Shortcut") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil)
                    .help(problem ?? "Add it to My Shortcuts")
            }
        }
        .padding(20)
        .frame(width: 540, height: 600, alignment: .top)
        .onAppear {
            draft = store.creatingDraft ?? Shortcut(name: "", kind: store.creatingKind, group: store.groupFilter ?? "")
            store.creatingDraft = nil
            nameFocused = true
        }
        .sheet(isPresented: $makingGroup) {
            GroupSheet { draft.group = $0 }.environment(store)
        }
    }

    // MARK: - Checks

    /// What stops it from being created, or nil.
    private var problem: String? {
        if case .error(let message) = ShellGenerator.validate(draft, among: store.shortcuts + [draft]) { return message }
        return nil
    }

    /// The name on its own: free, taken by a command on this Mac, or not allowed.
    @ViewBuilder private var nameCheck: some View {
        let name = draft.name
        if name.isEmpty {
            // Takes the same space as a check, so the sheet doesn't move when you start typing.
            Label("Short and easy to type. Letters, numbers, “-”, “_” or “.”.", systemImage: "info.circle")
                .foregroundStyle(.secondary).font(.caption)
        } else {
            // Check the name alone, so an empty folder or command doesn't show up here.
            let probe = Shortcut(name: name, kind: .command, command: "true")
            if case .error(let message) = ShellGenerator.validate(probe, among: store.shortcuts + [probe]) {
                Label(message, systemImage: "xmark.circle.fill").foregroundStyle(.red).font(.caption)
            } else if let path = ShellGenerator.existingCommand(named: name) {
                Label("Allowed, but it replaces \(path) in your terminal.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).font(.caption)
            } else {
                Label("Free to use. Nothing else on your Mac is called \(name).", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green).font(.caption)
            }
        }
    }

    // MARK: - Fields per kind

    private var appFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("App") {
                HStack {
                    if !draft.appPath.isEmpty {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: draft.appPath))
                            .resizable().frame(width: 18, height: 18)
                        Text(draft.appName)
                    } else {
                        Text("No app chosen").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Menu("Choose") {
                        ForEach(AppFinder.installedSuggestions(), id: \.path) { app in
                            Button(app.name) { pickApp(app.path) }
                        }
                        Divider()
                        Button("Other App…") { chooseApp() }
                    }
                    .fixedSize()
                }
            }
            Toggle("Open the current folder when used without a file", isOn: $draft.defaultToCurrentFolder)
        }
    }

    private var folderFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Folder") {
                HStack {
                    TextField("Folder", text: $draft.folderPath, prompt: Text("~/Projects"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                    Button("Choose…") { chooseFolder() }
                }
            }
            field("When you type it") {
                BoxPicker(selection: $draft.folderAction,
                          options: FolderAction.allCases.map { .init(value: $0, title: $0.title) }, fill: true)
            }
        }
    }

    private var commandFields: some View {
        field("Command") {
            TextEditor(text: $draft.command)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 72)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: Corner.radius))
                .overlay(RoundedRectangle(cornerRadius: Corner.radius).stroke(.separator))
            Text("Use $1 for the first word you type after the name, \"$@\" for all of them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Preview

    /// A terminal that shows what typing the name does.
    private var preview: some View {
        let name = draft.name.isEmpty ? draft.kind.example : draft.name
        let folder = (draft.folderPath.isEmpty ? "~/Projects" : draft.folderPath as NSString).abbreviatingWithTildeInPath
        return VStack(alignment: .leading, spacing: 3) {
            (Text("~ % ").foregroundStyle(.secondary) + Text(name).foregroundStyle(.green))
            switch draft.kind {
            case .goToFolder:
                switch draft.folderAction {
                case .terminal: Text("\(folder) % ▌").foregroundStyle(.secondary)
                case .finder: Text("Opens \(folder) in Finder").foregroundStyle(.secondary)
                case .both: Text("\(folder) % ▌   and it opens in Finder").foregroundStyle(.secondary)
                }
            case .openApp:
                Text("Opens \(draft.defaultToCurrentFolder ? "the current folder" : "the file or folder you type after it") in \(draft.appName.isEmpty ? "the app" : draft.appName)")
                    .foregroundStyle(.secondary)
            case .command:
                Text(draft.command.isEmpty ? "runs your command" : "runs: \(draft.command.split(separator: "\n").first ?? "")")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .font(.system(.callout, design: .monospaced))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: Corner.radius))
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            content()
        }
    }

    // MARK: - Actions

    private func create() {
        guard problem == nil else { return }
        store.add(draft)
        dismiss()
    }

    /// Fills in the name from the app or folder, unless the user typed one.
    private func suggest(_ name: String) {
        guard draft.name.isEmpty || draft.name == suggested, !name.isEmpty,
              !store.hasShortcut(named: name) else { return }
        draft.name = name
        suggested = name
    }

    private func pickApp(_ path: String) {
        draft.appPath = path
        suggest(draft.appName.lowercased().replacingOccurrences(of: " ", with: ""))
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Choose App"
        if panel.runModal() == .OK, let url = panel.url { pickApp(url.path) }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose Folder"
        if panel.runModal() == .OK, let url = panel.url {
            draft.folderPath = (url.path as NSString).abbreviatingWithTildeInPath
            suggest(Catalog.commandName(for: url.lastPathComponent))
        }
    }
}
