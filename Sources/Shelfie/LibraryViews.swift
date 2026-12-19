import SwiftUI

// MARK: - Ideas

/// The topics of the ideas. The cards of the chosen topic show on the right.
struct IdeasList: View {
    @Environment(ShortcutStore.self) private var store
    @Binding var topic: String?

    var body: some View {
        let topics = Catalog.topics(of: store.ideas)
        List(selection: $topic) {
            // Folders found on this Mac first, on their own, then the ready made topics.
            Section {
                ForEach(topics.filter { $0 == Catalog.fromYourMac }, id: \.self, content: row)
            }
            Section("Topics") {
                ForEach(topics.filter { $0 != Catalog.fromYourMac }, id: \.self, content: row)
            }
        }
        .listStyle(.sidebar)
        .onAppear {
            store.refreshIdeas()
            if topic == nil { topic = Catalog.topics(of: store.ideas).first }
        }
    }

    private func row(_ topic: String) -> some View {
        Label(topic, systemImage: Catalog.symbol(forTopic: topic))
            .badge(store.ideas.filter { $0.topic == topic }.count)
            .tag(topic)
    }
}

/// The ideas of one topic as cards, or every match while searching.
struct IdeaCards: View {
    @Environment(ShortcutStore.self) private var store
    let topic: String?
    let search: String
    /// The idea whose page is open, instead of the cards.
    @State private var open: Idea.ID?

    private var ideas: [Idea] {
        if !search.isEmpty {
            return store.ideas.filter {
                $0.shortcut.name.localizedCaseInsensitiveContains(search)
                    || $0.summary.localizedCaseInsensitiveContains(search)
            }
        }
        return store.ideas.filter { $0.topic == topic }
    }

    private var title: String { search.isEmpty ? (topic ?? "Ideas") : "Results" }

    var body: some View {
        Group {
            if let id = open, let idea = store.ideas.first(where: { $0.id == id }) {
                IdeaPage(idea: idea, back: search.isEmpty ? (topic ?? "Ideas") : "Results") { open = nil }
            } else {
                cards
            }
        }
        .onChange(of: topic) { open = nil }
        .onChange(of: search) { open = nil }
    }

    private var cards: some View {
        let ideas = ideas
        let missing = ideas.filter { !store.hasShortcut(named: $0.shortcut.name) }
        let added = ideas.count - missing.count
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.title3.weight(.semibold))
                Text("\(ideas.count) idea\(ideas.count == 1 ? "" : "s")" + (added > 0 ? " · \(added) added" : ""))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add All \(missing.count)") {
                    for idea in missing { store.adopt(idea.shortcut, select: false) }
                    store.flash("Added \(missing.count) shortcut\(missing.count == 1 ? "" : "s") to My Shortcuts")
                }
                .disabled(missing.isEmpty)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            Divider()

            ScrollView {
                if ideas.isEmpty {
                    ContentUnavailableView.search(text: search).padding(.top, 60)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
                        ForEach(ideas) { idea in IdeaCard(idea: idea) { open = idea.id } }
                    }
                    .padding(20)
                }
            }

            Divider()
            Label(footnote, systemImage: "lightbulb")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 8)
        }
    }

    private var footnote: String {
        let group = search.isEmpty ? ideas.first?.category : nil
        let lands = group.map { "Added ideas land in the \($0) group." } ?? "Added ideas land in their topic's group."
        return lands + " Click a card to see what it does before you add it."
    }
}

private struct IdeaCard: View {
    @Environment(ShortcutStore.self) private var store
    let idea: Idea
    let openPage: () -> Void
    @State private var hovering = false

    var body: some View {
        let s = idea.shortcut
        let added = store.shortcuts.first { $0.name == s.name }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ShortcutIcon(shortcut: s, size: 26)
                Text(s.name).font(.system(.body, design: .monospaced).weight(.semibold))
                Spacer(minLength: 4)
                if added != nil {
                    Label("Added", systemImage: "checkmark.circle")
                        .font(.callout)
                        .foregroundStyle(.green)
                } else {
                    Button("Add") {
                        store.adopt(s, select: false)
                        store.flash("Added “\(s.name)” to My Shortcuts")
                    }
                    .controlSize(.small)
                }
            }
            Text(idea.summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
            Text("$ \(idea.usage)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.green)
                .lineLimit(1)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(hovering ? Color.accentColor.opacity(0.6) : Color(nsColor: .separatorColor)))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onHover { hovering = $0 }
        .onTapGesture(perform: openPage)
        .help("Click to see what it does")
    }
}

/// One idea on its own page: what it does, how to type it, what it needs and its code, before it's added.
struct IdeaPage: View {
    @Environment(ShortcutStore.self) private var store
    let idea: Idea
    let back: String
    let close: () -> Void

    var body: some View {
        let s = idea.shortcut
        let added = store.shortcuts.first { $0.name == s.name }
        VStack(spacing: 0) {
            HStack {
                Button(action: close) {
                    Label(back, systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .help("Back to \(back)")
                Spacer()
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()

            Form {
                Section {
                    HStack(spacing: 14) {
                        ShortcutIcon(shortcut: s, size: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.name).font(.system(size: 24, weight: .semibold, design: .monospaced))
                            Text(idea.summary).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let added {
                            Button("Show in My Shortcuts") {
                                store.groupFilter = nil
                                store.section = .mine
                                store.selection = added.id
                            }
                        } else {
                            Button {
                                store.adopt(s, select: false)
                                store.flash("Added “\(s.name)” to My Shortcuts")
                            } label: {
                                Label("Add", systemImage: "plus")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("What it does") {
                    Text(explanation(s))
                        .fixedSize(horizontal: false, vertical: true)
                    if let requirement = idea.requirement {
                        LabeledContent("Needs", value: requirement)
                    }
                    if s.kind == .goToFolder, !FileManager.default.fileExists(atPath: (s.folderPath as NSString).expandingTildeInPath) {
                        Label("This folder doesn't exist on your Mac. You can pick another one after adding it.",
                              systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("How to use it") {
                    LabeledContent("Type in the terminal") {
                        Text(idea.usage).font(.system(.body, design: .monospaced))
                    }
                    LabeledContent("Kind", value: s.kind.title)
                    LabeledContent("Lands in the group", value: idea.category)
                }

                Section("Code") {
                    CodeBlock(code: s.kind == .command ? s.command : ShellGenerator.function(for: s))
                }

                if added != nil {
                    Section {
                        Label("Already in My Shortcuts. Changes you make there stay yours.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    /// What happens when you type it, in plain words.
    private func explanation(_ s: Shortcut) -> String {
        switch s.kind {
        case .openApp:
            return "Typing \(s.name) opens the folder you're in with \(s.appName.isEmpty ? "an app" : s.appName). Add a file's name to open that instead."
        case .goToFolder:
            return "Typing \(s.name) takes you to \((s.folderPath as NSString).abbreviatingWithTildeInPath), from wherever you are."
        case .command:
            let lines = s.command.split(separator: "\n").count
            let runs = lines > 1 ? "runs the \(lines) lines of code below, one after another" : "runs the command below"
            let extra = idea.usage.dropFirst(s.name.count).trimmingCharacters(in: .whitespaces)
            return extra.isEmpty
                ? "Typing \(s.name) \(runs), so you don't have to remember it."
                : "Typing \(idea.usage) \(runs), with what you typed after the name (\(extra)) filled in."
        }
    }
}

// MARK: - macOS basics

struct BasicsList: View {
    @Environment(ShortcutStore.self) private var store
    let search: String
    @Binding var selection: Catalog.Basic.ID?
    @AppStorage("showUndescribedCommands") private var showAll = false

    /// Installed commands without a manual page are mostly system helpers, so they stay hidden unless you ask.
    private var installed: [Catalog.Basic] {
        showAll ? store.installedCommands : store.installedCommands.filter(\.hasManual)
    }
    private var hiddenCount: Int { store.installedCommands.count - store.installedCommands.filter(\.hasManual).count }

    private func matches(_ item: Catalog.Basic) -> Bool {
        search.isEmpty
            || item.title.localizedCaseInsensitiveContains(search)
            || item.summary.localizedCaseInsensitiveContains(search)
            || item.examples.contains { $0.code.localizedCaseInsensitiveContains(search) }
    }

    /// The hand written basics first, then everything installed on this Mac, grouped by where it came from.
    private var sections: [(title: String, items: [Catalog.Basic])] {
        let written = [Catalog.Basic.Kind.unix, .command, .key].map { kind in
            (kind.rawValue, Catalog.basics.filter { $0.kind == kind && matches($0) })
        }
        let found = InstalledCommands.Source.allCases.map { source in
            (source.rawValue, installed.filter { $0.group == source.rawValue && matches($0) })
        }
        return (written + found).filter { !$0.1.isEmpty }.map { (title: $0.0, items: $0.1) }
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(sections, id: \.title) { section in
                Section {
                    ForEach(section.items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(.body, design: item.kind == .key ? .default : .monospaced).weight(.medium))
                            Text(item.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .tag(item.id)
                    }
                } header: {
                    Text("\(section.title)  \(section.items.count)")
                }
            }
            if store.installedCommands.isEmpty {
                Section("Installed on this Mac") {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Looking for the commands on this Mac…").foregroundStyle(.secondary)
                    }
                }
            } else if hiddenCount > 0 && search.isEmpty {
                Section {
                    Toggle(isOn: $showAll) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show \(hiddenCount) commands without a manual")
                            Text("Mostly helpers macOS uses by itself")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
        }
    }
}

struct BasicDetail: View {
    @Environment(ShortcutStore.self) private var store
    let item: Catalog.Basic
    @State private var manual: InstalledCommands.Manual?
    @State private var loadingManual = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    SymbolTile(symbol: symbol, color: color, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 22, weight: .semibold,
                                          design: item.kind == .key ? .default : .monospaced))
                        Text(item.summary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let man = item.manPage, let url = URL(string: "x-man-page://\(man)") {
                        Button("Open Manual") { NSWorkspace.shared.open(url) }
                            .help("Opens the full manual for \(man) in Terminal")
                    }
                }
                .padding(.vertical, 4)
            }

            if !item.examples.isEmpty {
                Section("Examples") {
                    ForEach(item.examples, id: \.self) { example in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(example.meaning.prefix(1).uppercased() + example.meaning.dropFirst())
                                .foregroundStyle(.secondary)
                            HStack(alignment: .top) {
                                CodeBlock(code: example.code)
                                if item.kind != .key {
                                    Button {
                                        makeShortcut(from: example)
                                    } label: {
                                        Image(systemName: "plus.circle")
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Make this a shortcut")
                                    .padding(.top, 10)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if item.kind == .key {
                Section {
                    Label("Works in Terminal, iTerm and most other terminal apps.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }

            if item.kind == .installed {
                if loadingManual {
                    Section { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
                }
                if let manual, !manual.usage.isEmpty {
                    Section("How to use it") {
                        CodeBlock(code: manual.usage.joined(separator: "\n"))
                    }
                }
                if let manual, !manual.about.isEmpty {
                    Section("What it does") {
                        Text(manual.about)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if item.kind == .installed, let path = item.path {
                Section {
                    LabeledContent("Where it lives") {
                        Text((path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    if let group = item.group { LabeledContent("Came with", value: group.replacingOccurrences(of: "Installed with ", with: "")) }
                    HStack {
                        Spacer()
                        Button("Make a Shortcut…") { makeShortcut(from: Catalog.Example(code: item.title, meaning: item.summary)) }
                            .help("Creates a shortcut that runs \(item.title)")
                    }
                } footer: {
                    Text(item.hasManual
                         ? "Found on this Mac. Open Manual shows everything it can do."
                         : "Found on this Mac. It has no manual page, but most commands explain themselves with \(item.title) --help.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task(id: item.id) {
            manual = nil
            guard item.kind == .installed, item.hasManual else { return }
            loadingManual = true
            let name = item.title
            manual = await Task.detached(priority: .userInitiated) { InstalledCommands.manual(for: name) }.value
            loadingManual = false
        }
    }

    private var symbol: String {
        switch item.kind {
        case .key: "keyboard"
        case .unix: "chevron.left.forwardslash.chevron.right"
        case .command: "apple.logo"
        case .installed: item.group == InstalledCommands.Source.homebrew.rawValue ? "mug" : "terminal"
        }
    }

    private var color: Color {
        switch item.kind {
        case .key: .teal
        case .unix: .indigo
        case .command: .pink
        case .installed: item.group == InstalledCommands.Source.homebrew.rawValue ? .orange : .gray
        }
    }

    private func makeShortcut(from example: Catalog.Example) {
        var s = Shortcut.new(existing: store.shortcuts)
        s.kind = .command
        s.command = example.code
        s.note = example.meaning.prefix(1).uppercased() + example.meaning.dropFirst()
        store.adopt(s)
        store.flash("Created a shortcut. Give it a name you'll remember.")
    }
}

// MARK: - Found in shell

struct FoundList: View {
    @Environment(ShortcutStore.self) private var store
    let search: String
    @Binding var selection: FoundShortcut.ID?

    private var files: [String] {
        var seen = Set<String>()
        return store.found.map(\.file).filter { seen.insert($0).inserted }
    }

    private func items(in file: String) -> [FoundShortcut] {
        store.found.filter {
            $0.file == file && (search.isEmpty
                || $0.name.localizedCaseInsensitiveContains(search)
                || $0.body.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(files, id: \.self) { file in
                let list = items(in: file)
                if !list.isEmpty {
                    Section((file as NSString).abbreviatingWithTildeInPath) {
                        ForEach(list) { item in
                            HStack(spacing: 10) {
                                SymbolTile(symbol: item.kind == .alias ? "arrow.turn.down.right" : "curlybraces",
                                           color: .purple, size: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.system(.body, design: .monospaced).weight(.medium))
                                    Text(item.body.replacingOccurrences(of: "\n", with: " "))
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if store.hasShortcut(named: item.name) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .help("Already in My Shortcuts")
                                }
                            }
                            .padding(.vertical, 2)
                            .tag(item.id)
                        }
                    }
                }
            }
        }
        .overlay {
            if store.found.isEmpty {
                ContentUnavailableView("Nothing Found", systemImage: "magnifyingglass",
                                       description: Text("No aliases or functions in your shell files. Everything you make lives in My Shortcuts."))
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { store.rescan() } label: { Label("Scan Again", systemImage: "arrow.clockwise") }
                    .help("Scan your shell files again")
                Button { store.importAllFound() } label: { Label("Import All", systemImage: "square.and.arrow.down.on.square") }
                    .help("Import everything that isn't in My Shortcuts yet")
                    .disabled(store.found.allSatisfy { store.hasShortcut(named: $0.name) })
            }
        }
    }
}

struct FoundDetail: View {
    @Environment(ShortcutStore.self) private var store
    let item: FoundShortcut

    var body: some View {
        let existing = store.shortcuts.first { $0.name == item.name }
        Form {
            Section {
                HStack(spacing: 14) {
                    SymbolTile(symbol: item.kind == .alias ? "arrow.turn.down.right" : "curlybraces",
                               color: .purple, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        Text("\(item.kind == .alias ? "Alias" : "Function") in \(item.displayFile), line \(item.line)")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let existing {
                        Button("Show in My Shortcuts") {
                            store.section = .mine
                            store.selection = existing.id
                        }
                    } else {
                        Button {
                            store.adopt(item.asShortcut(), select: false)
                            store.flash("Imported “\(item.name)”")
                        } label: {
                            Label("Import", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("In your file") {
                CodeBlock(code: item.original)
                Button("Open \(item.displayFile)") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: item.file))
                }
            }

            Section {
                Label {
                    Text("Importing copies it into My Shortcuts and leaves your file alone. Once you're happy, you can delete the original line yourself. Until then the app's version wins, because it loads last.")
                } icon: {
                    Image(systemName: "info.circle")
                }
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
