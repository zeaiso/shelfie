import SwiftUI

/// The editor for people who live in the terminal: the shortcut as the real shell function,
/// with labels in the margin that explain each line, a place to try it, and a status line.
struct TerminalEditor: View {
    @Environment(ShortcutStore.self) private var store
    let id: Shortcut.ID

    private var shortcut: Binding<Shortcut> {
        Binding(
            get: { store.binding(for: id) ?? Shortcut(name: "", kind: .command) },
            set: { store.update($0) }
        )
    }

    var body: some View {
        let s = shortcut.wrappedValue
        let validation = ShellGenerator.validate(s, among: store.shortcuts)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    code(s, validation)
                    TryIt(shortcut: s, problem: validation.isError ? validation.message : nil)
                }
                .padding(.horizontal, 28).padding(.vertical, 24)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            StatusLine(shortcut: shortcut, validation: validation)
        }
        .font(.system(.body, design: .monospaced))
        .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
        // macOS puts the cursor in the first field and selects it all, so a stray key would replace the note.
        // Start with nothing focused; click a line to edit it.
        .task { NSApp.keyWindow?.makeFirstResponder(nil) }
    }

    // MARK: - The function, line by line

    private func code(_ s: Shortcut, _ validation: ValidationResult) -> some View {
        var number = 0
        func next() -> Int { number += 1; return number }
        return VStack(alignment: .leading, spacing: 6) {
            line(next(), "note", hint: "Shown as a comment and in the list") {
                HStack(spacing: 0) {
                    Text("# ").foregroundStyle(.secondary)
                    // A width instead of fixedSize: while editing, a fixed size field grows over the "# ".
                    TextField("note", text: shortcut.note, prompt: Text("what it does"))
                        .textFieldStyle(.plain)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 120, maxWidth: 460, alignment: .leading)
                }
            }
            line(next(), "group") {
                HStack(spacing: 0) {
                    Text("# group: ").foregroundStyle(.secondary)
                    Menu {
                        Button("No Group") { store.setGroup("", for: id) }
                        ForEach(store.groups, id: \.self) { group in
                            Button {
                                store.setGroup(group, for: id)
                            } label: {
                                Label { Text(group) } icon: { Image(nsImage: store.color(ofGroup: group).dot) }
                            }
                        }
                        Divider()
                        Button("New Group…") { store.groupSheet = GroupSheetRequest(moving: id) }
                    } label: {
                        Text(s.group.isEmpty ? "none" : s.group.lowercased())
                            .foregroundStyle(s.group.isEmpty ? Color.secondary : store.color(ofGroup: s.group).color)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
            line(next(), nil) { Text(" ") }
            line(next(), "name", hint: nameHint(s), hintColor: nameHintColor(s, validation)) {
                HStack(spacing: 0) {
                    TextField("name", text: shortcut.name, prompt: Text("name"))
                        .textFieldStyle(.plain)
                        .fixedSize()
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: Corner.small))
                        .overlay(RoundedRectangle(cornerRadius: Corner.small).stroke(Color.accentColor.opacity(0.6)))
                    Text("() {")
                }
            }
            bodyLines(s, start: number + 1)
            line(number + 1 + bodyLineCount(s), nil) { Text("}") }
        }
    }

    /// Installed apps for the app menu, looked up once instead of on every keystroke.
    private static let apps = AppFinder.installedSuggestions()

    /// The lines inside the function: the command itself, or what the app or folder shortcut does.
    @ViewBuilder private func bodyLines(_ s: Shortcut, start: Int) -> some View {
        switch s.kind {
        case .command:
            line(start, "command", hint: argumentHint(s), multiline: true) {
                TextEditor(text: shortcut.command)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: CGFloat(max(1, bodyLineCount(s))) * 20 + 6)
                    .padding(.leading, 12)
            }
        case .goToFolder:
            line(start, "folder", hint: s.folderAction.title) {
                HStack(spacing: 0) {
                    Text("  cd ").foregroundStyle(.secondary)
                    TextField("folder", text: shortcut.folderPath, prompt: Text("~/Projects"))
                        .textFieldStyle(.plain)
                        .foregroundStyle(.green)
                        .fixedSize()
                }
            }
        case .openApp:
            line(start, "app", hint: s.defaultToCurrentFolder ? "the current folder, or a file you give it" : "a file you give it") {
                HStack(spacing: 0) {
                    Text("  open -a ").foregroundStyle(.secondary)
                    Menu {
                        ForEach(Self.apps, id: \.path) { app in
                            Button(app.name) { shortcut.wrappedValue.appPath = app.path }
                        }
                    } label: {
                        Text("\"\(s.appName.isEmpty ? "choose an app" : s.appName)\"").foregroundStyle(.green)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
        }
    }

    private func bodyLineCount(_ s: Shortcut) -> Int {
        s.kind == .command ? max(1, s.command.components(separatedBy: "\n").count) : 1
    }

    /// One line: its label in the margin, its number, the code, and a quiet hint after it.
    private func line<Content: View>(_ number: Int, _ label: String?, hint: String? = nil, hintColor: Color = .secondary,
                                     multiline: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: multiline ? .top : .firstTextBaseline, spacing: 12) {
            Text(label?.uppercased() ?? "")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 64, alignment: .trailing)
            Text("\(number)")
                .foregroundStyle(.tertiary)
                .frame(width: 22, alignment: .trailing)
            content()
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(hintColor)
                    .padding(.leading, 8)
            }
            Spacer(minLength: 0)
        }
    }

    private func nameHint(_ s: Shortcut) -> String {
        guard !s.name.isEmpty else { return "" }
        // Check the name on its own, with the same id so the shortcut doesn't clash with itself.
        if case .error(let message) = ShellGenerator.validate(Shortcut(id: s.id, name: s.name, kind: .command, command: "true"),
                                                              among: store.shortcuts) {
            return message
        }
        if let path = ShellGenerator.existingCommand(named: s.name) { return "replaces \(path)" }
        return "✓ Free on this Mac"
    }

    private func nameHintColor(_ s: Shortcut, _ validation: ValidationResult) -> Color {
        let hint = nameHint(s)
        return hint.hasPrefix("✓") ? .green : hint.hasPrefix("replaces") ? .orange : .red
    }

    /// "$1 = first word you type, 8000 if empty"
    private func argumentHint(_ s: Shortcut) -> String? {
        let c = s.command
        if c.contains("$@") || c.contains("$*") { return "\"$@\" = every word you type" }
        guard c.contains("$1") || c.contains("${1") else { return nil }
        if let range = c.range(of: #"\$\{1:-([^}]*)\}"#, options: .regularExpression) {
            let fallback = c[range].dropFirst(5).dropLast()
            return "$1 = first word you type, \(fallback) if empty"
        }
        return "$1 = first word you type"
    }
}

// MARK: - Try it

/// Type what you'd type after the name, press Return, and see what it prints. Nothing is saved.
private struct TryIt: View {
    let shortcut: Shortcut
    /// Why it can't run yet, or nil when it can.
    let problem: String?
    private var blocked: Bool { problem != nil }
    @Environment(ShortcutStore.self) private var store
    @State private var arguments = ""
    @State private var output = ""
    @State private var running = false
    private static let limit: TimeInterval = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TRY IT").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(shortcut.kind == .command
                     ? "Really runs it, in your home folder, for up to \(Int(Self.limit)) seconds."
                     : "Opens it like typing it would.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            HStack(spacing: 0) {
                Text("~ % ").foregroundStyle(.secondary)
                Text(shortcut.name).foregroundStyle(.green)
                Text(" ")
                TextField("", text: $arguments, prompt: Text(shortcut.kind == .command ? "words to pass, then Return"
                                                            : shortcut.kind == .openApp ? "a file or folder, or just Return" : "press Return"))
                    .textFieldStyle(.plain)
                    .onSubmit(run)
                    .disabled(running || blocked)
                if running { ProgressView().controlSize(.small) }
            }
            if let problem {
                Text("Fix this first: \(problem)").foregroundStyle(.orange).font(.caption)
            } else if !output.isEmpty {
                Text(output)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: Corner.radius))
        .overlay(RoundedRectangle(cornerRadius: Corner.radius).stroke(Color(nsColor: .separatorColor)))
        .padding(.leading, 98)
        .onChange(of: shortcut.id) { output = ""; arguments = "" }
    }

    private func run() {
        guard !running, !blocked else { return }
        guard shortcut.kind == .command else {
            let opened: Bool
            if shortcut.kind == .openApp {
                // Like the function: the files you typed, or the folder you're in (here: home) when it's set to.
                let home = FileManager.default.homeDirectoryForCurrentUser
                var items = ShellWords.split(arguments).map {
                    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, relativeTo: home).standardizedFileURL
                }
                if items.isEmpty, shortcut.defaultToCurrentFolder { items = [home] }
                opened = Runner.open(shortcut, with: items, store: store)
            } else {
                opened = Runner.run(shortcut, store: store)
            }
            output = opened ? RunNotice.text(for: shortcut) : (store.lastError ?? "Couldn't open it.")
            return
        }
        running = true
        output = ""
        let s = shortcut
        let words = ShellWords.split(arguments)
        Task {
            do {
                let text = try await BackgroundShell.run(ShellGenerator.function(for: s) + "\n" + s.name + #" "$@""#,
                                                         arguments: words,
                                                         in: FileManager.default.homeDirectoryForCurrentUser.path,
                                                         timeout: Self.limit)
                output = text.isEmpty ? "(no output)" : text
            } catch let error as ActionError {
                output = error.message
            } catch {
                output = error.localizedDescription
            }
            running = false
        }
    }
}

// MARK: - Status line

/// Type, on or off, the shell checks and where else it shows up, at a glance.
private struct StatusLine: View {
    @Environment(ShortcutStore.self) private var store
    @Binding var shortcut: Shortcut
    let validation: ValidationResult
    @AppStorage(Prefs.showInMenuBar) private var showInMenuBar = false

    var body: some View {
        let s = shortcut
        HStack(spacing: 14) {
            Text(s.kind.title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(s.kind.color)
            Button {
                shortcut.isEnabled.toggle()
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(s.isEnabled ? .green : .secondary).frame(width: 6, height: 6)
                    Text(s.isEnabled ? "on" : "off")
                }
            }
            .buttonStyle(.plain)
            .help(s.isEnabled ? "Turn it off" : "Turn it on")
            Text(shells(s))
            Spacer()
            Button {
                shortcut.inShortcutsApp.toggle()
            } label: {
                Text("spotlight \(s.inShortcutsApp ? "✓" : "–")")
            }
            .buttonStyle(.plain)
            .help("Show in Shortcuts app and Spotlight. Click to change.")
            Text("menu bar \(showInMenuBar && s.isEnabled ? "✓" : "–")")
            let lines = ShellGenerator.function(for: s).components(separatedBy: "\n").count
            Text("\(lines) lines")
        }
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(.secondary)
        .padding(.trailing, 14)
        .frame(height: 24)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    /// "zsh ✓ bash ✓ fish ✓" for the connected shells.
    private func shells(_ s: Shortcut) -> String {
        let connected = ShellKind.allCases.filter { store.connectedShells.contains($0) }
        let shells = connected.isEmpty ? [ShellKind.zsh, .bash] : connected
        return shells.map { shell in
            let works = !validation.isError && (shell != .bash || ShellGenerator.worksInBash(s))
            return "\(shell.title) \(works ? "✓" : "✗")"
        }.joined(separator: " ")
    }
}
