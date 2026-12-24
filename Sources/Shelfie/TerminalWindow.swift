import SwiftUI

/// The window for people who live in the terminal: a folder tree instead of a sidebar, tabs for the
/// shortcuts you have open, and each one edited as its real shell function. Same data, different look.
struct TerminalWindow: View {
    @Environment(ShortcutStore.self) private var store
    @State private var filter = ""
    /// Shortcuts open as tabs, in the order they were opened.
    @State private var tabs: [Shortcut.ID] = []
    @State private var ideaTopic: String?
    @State private var basicSelection: Catalog.Basic.ID?
    @State private var foundSelection: FoundShortcut.ID?

    var body: some View {
        NavigationSplitView {
            TreeSidebar(filter: $filter)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            detail
        }
        .onChange(of: store.selection) { _, id in open(id) }
        .onChange(of: store.shortcuts.map(\.id)) { _, ids in tabs.removeAll { !ids.contains($0) } }
        .onAppear { open(store.selection) }
    }

    @ViewBuilder private var detail: some View {
        switch store.section {
        case .mine:
            if store.shortcuts.isEmpty {
                FirstRunView()
            } else {
                VStack(spacing: 0) {
                    TabStrip(tabs: $tabs)
                    if let id = store.selection, store.binding(for: id) != nil {
                        TerminalEditor(id: id).id(id)
                    } else {
                        Text("Pick a shortcut in ~/shortcuts, or press ⌘N.")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .toolbar {
                    BoxedItem {
                        if let id = store.selection, let s = store.binding(for: id) {
                            Button { Runner.run(s, store: store) } label: {
                                Label("Run", systemImage: "play.fill").labelStyle(.titleAndIcon)
                            }
                            .keyboardShortcut("r")
                            .disabled(ShellGenerator.validate(s, among: store.shortcuts).isError)
                            .help("Run it in \(TerminalApp.current.title) (⌘R)")
                        }
                    }
                }
            }
        case .ideas:
            HStack(spacing: 0) {
                IdeasList(topic: $ideaTopic).frame(width: 220)
                Divider()
                IdeaCards(topic: ideaTopic, search: "")
            }
        case .basics:
            HStack(spacing: 0) {
                BasicsList(search: "", selection: $basicSelection).frame(width: 280)
                Divider()
                if let id = basicSelection, let item = store.allBasics.first(where: { $0.id == id }) {
                    BasicDetail(item: item)
                } else {
                    placeholder("Pick a command to see what it does.")
                }
            }
        case .found:
            HStack(spacing: 0) {
                FoundList(search: "", selection: $foundSelection).frame(width: 280)
                Divider()
                if let id = foundSelection, let item = store.found.first(where: { $0.id == id }) {
                    FoundDetail(item: item)
                } else {
                    placeholder("Aliases and functions already in your shell files.")
                }
            }
        }
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(.system(.body, design: .monospaced))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func open(_ id: Shortcut.ID?) {
        guard let id, store.binding(for: id) != nil, !tabs.contains(id) else { return }
        tabs.append(id)
    }
}

// MARK: - The folder tree

/// What the tree can select.
private enum TreeItem: Hashable {
    case section(AppSection)
    case shortcut(Shortcut.ID)
}

struct TreeSidebar: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @Binding var filter: String

    private var selection: Binding<TreeItem?> {
        Binding(
            get: {
                if store.section == .mine, let id = store.selection { return .shortcut(id) }
                return store.section == .mine ? nil : .section(store.section)
            },
            set: { item in
                switch item {
                case .section(let section): store.section = section
                case .shortcut(let id): store.groupFilter = nil; store.section = .mine; store.selection = id
                case nil: break
                }
            })
    }

    private func matches(_ s: Shortcut) -> Bool {
        filter.isEmpty || s.name.localizedCaseInsensitiveContains(filter) || s.group.localizedCaseInsensitiveContains(filter)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("/").foregroundStyle(.secondary)
                TextField("filter", text: $filter, prompt: Text("filter"))
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: Corner.radius))
            .padding(.horizontal, 10).padding(.vertical, 8)

            List(selection: selection) {
                Section("~/discover") {
                    folder("ideas/", count: store.ideas.count).tag(TreeItem.section(.ideas))
                    folder("basics/", count: Catalog.basics.count + store.installedCommands.filter(\.hasManual).count)
                        .tag(TreeItem.section(.basics))
                    folder("found/", count: store.found.filter { !store.hasShortcut(named: $0.name) }.count)
                        .tag(TreeItem.section(.found))
                }
                Section("~/shortcuts") {
                    ForEach(store.shortcuts.filter { $0.group.isEmpty && matches($0) }) { file($0, indent: 0) }
                    ForEach(store.groups, id: \.self) { group in
                        let items = store.shortcuts.filter { $0.group == group && matches($0) }
                        if !items.isEmpty || filter.isEmpty {
                            Text("\(group.lowercased())/")
                                .font(Self.mono)
                                .foregroundStyle(store.color(ofGroup: group).color)
                                .contextMenu { GroupMenu(group: group) }
                                .selectionDisabled()
                            ForEach(items) { file($0, indent: 14) }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .environment(\.defaultMinListRowHeight, 22)

            VStack(alignment: .leading, spacing: 6) {
                Button { store.startCreating() } label: {
                    HStack {
                        Text("+ new shortcut")
                        Spacer()
                        Text("⌘N").foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: Corner.radius))
                HStack(spacing: 6) {
                    Circle().fill(store.connectedShells.isEmpty ? Color.orange : .green).frame(width: 6, height: 6)
                    Text(store.connectedShells.isEmpty
                         ? "not connected"
                         : ShellKind.allCases.filter { store.connectedShells.contains($0) }.map(\.title).joined(separator: " "))
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
            .padding(10)
        }
        .font(.system(.body, design: .monospaced))
    }

    static let mono = Font.system(size: 12, design: .monospaced)

    private func folder(_ name: String, count: Int) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text("\(count)").foregroundStyle(.tertiary).font(.caption)
        }
        .font(Self.mono)
    }

    private func file(_ s: Shortcut, indent: CGFloat) -> some View {
        let validation = ShellGenerator.validate(s, among: store.shortcuts)
        let problem = validation.message != nil
        return HStack {
            Text(s.isEnabled ? s.name : "# \(s.name)")
                .foregroundStyle(s.isEnabled ? .primary : .secondary)
            Spacer()
            if !s.isEnabled {
                Text("off").foregroundStyle(.tertiary).font(.caption)
            } else if problem {
                Text("!").foregroundStyle(.orange).fontWeight(.bold)
            }
        }
        .font(Self.mono)
        .padding(.leading, indent)
        .tag(TreeItem.shortcut(s.id))
        .contextMenu {
            Button("Run in \(TerminalApp.current.title)") { Runner.run(s, store: store) }
                .disabled(validation.isError)
            Button(s.isEnabled ? "Disable" : "Enable") { var c = s; c.isEnabled.toggle(); store.update(c) }
            Button("Duplicate") { store.duplicate(s.id) }
            Divider()
            Button("Delete", role: .destructive) { store.delete(s.id, undoManager: undoManager) }
        }
    }
}

// MARK: - Tabs

/// The shortcuts you have open, like files in a code editor.
private struct TabStrip: View {
    @Environment(ShortcutStore.self) private var store
    @Binding var tabs: [Shortcut.ID]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(tabs, id: \.self) { id in
                    if let s = store.binding(for: id) { tab(s) }
                }
            }
        }
        .frame(height: 32)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func tab(_ s: Shortcut) -> some View {
        let active = store.selection == s.id
        return HStack(spacing: 8) {
            Text(s.name.isEmpty ? "untitled" : s.name)
                .foregroundStyle(active ? .primary : .secondary)
            Button {
                close(s.id)
            } label: {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .help("Close tab")
        }
        .font(.system(.callout, design: .monospaced))
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
        .background(active ? Color(nsColor: .textBackgroundColor).opacity(0.5) : .clear)
        .overlay(alignment: .top) { if active { Rectangle().fill(Color.accentColor).frame(height: 2) } }
        .overlay(alignment: .trailing) { Divider() }
        .contentShape(Rectangle())
        .onTapGesture { store.selection = s.id }
    }

    private func close(_ id: Shortcut.ID) {
        guard let i = tabs.firstIndex(of: id) else { return }
        tabs.remove(at: i)
        if store.selection == id {
            store.selection = tabs.indices.contains(i) ? tabs[i] : tabs.last
        }
    }
}
