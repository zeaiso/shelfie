import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case mine, ideas, basics, found

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mine: "My Shortcuts"
        case .ideas: "Ideas"
        case .basics: "Terminal Basics"
        case .found: "Found in Shell"
        }
    }

    var symbol: String {
        switch self {
        case .mine: "star"
        case .ideas: "lightbulb"
        case .basics: "book"
        case .found: "magnifyingglass"
        }
    }

    var subtitle: String {
        switch self {
        case .mine: "Shortcuts you made"
        case .ideas: "Ready to add with one click"
        case .basics: "Commands and keys that already work"
        case .found: "Aliases already in your shell files"
        }
    }
}

/// Runs the selected shortcut. Always there, greyed out without a selection.
struct RunButton: View {
    @Environment(ShortcutStore.self) private var store

    var body: some View {
        let s = store.selection.flatMap { store.binding(for: $0) }
        Button { if let s { Runner.run(s, store: store) } } label: {
            Label(s.map(ShortcutEditor.runTitle) ?? "Try in \(TerminalApp.current.title)", systemImage: "play.fill")
                .labelStyle(.titleAndIcon)
        }
        .help(s.map(ShortcutEditor.runHelp) ?? "Select a shortcut to run it")
        .disabled(s == nil || ShellGenerator.validate(s!, among: store.shortcuts).isError)
    }
}

/// The toolbar's search field: the macOS search field at a fixed width, without the thick focus ring.
/// ⌘F jumps into it, Escape clears it.
struct ToolbarSearchField: NSViewRepresentable {
    @Binding var text: String
    let prompt: String

    func makeNSView(context: Context) -> NSSearchField {
        let field = FindableSearchField()
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.focusRingType = .none
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
        if field.placeholderString != prompt { field.placeholderString = prompt }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
            text.wrappedValue = field.stringValue
            // SwiftUI swaps the toolbar's field for a new one when a search selects another shortcut, and the
            // keyboard went nowhere. If that happened, hand the keyboard to the new field to keep typing.
            guard let window = field.window else { return }
            for delay in [0.05, 0.3] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard field.window == nil, let root = window.contentView?.superview,
                          let next = Self.searchField(in: root), next.currentEditor() == nil else { return }
                    guard window.makeFirstResponder(next) else { return }
                    next.currentEditor()?.selectedRange = NSRange(location: (next.stringValue as NSString).length, length: 0)
                }
            }
        }

        private static func searchField(in view: NSView) -> NSSearchField? {
            if let field = view as? FindableSearchField { return field }
            for sub in view.subviews { if let field = searchField(in: sub) { return field } }
            return nil
        }
    }
}

/// A search field that takes ⌘F for its window, like Finder's and Mail's.
private final class FindableSearchField: NSSearchField {
    private var monitor: Any?
    private lazy var height: NSLayoutConstraint = {
        let c = heightAnchor.constraint(equalToConstant: intrinsicContentSize.height)
        c.isActive = true
        return c
    }()

    // The toolbar lays the field out lower than its own height at first and lets it grow on the first
    // key press, so the text jumped. Hold it at its real height from the start.
    override func layout() {
        let wanted = intrinsicContentSize.height
        if wanted > 0, height.constant != wanted { height.constant = wanted }
        super.layout()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers == "f" else { return event }
            window.makeFirstResponder(self)
            return nil
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

/// What the sidebar can select: a section, or one group of My Shortcuts.
enum SidebarItem: Hashable {
    case section(AppSection)
    case group(String)
}

struct ContentView: View {
    @Environment(ShortcutStore.self) private var store
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var search = ""
    @State private var showScript = false
    @State private var ideaTopic: String?
    @State private var basicSelection: Catalog.Basic.ID?
    @State private var foundSelection: FoundShortcut.ID?
    /// "standard" or "terminal": the whole window's look.
    @AppStorage("windowStyle") private var windowStyle = "standard"

    /// My Shortcuts is empty: one welcome screen instead of an empty list next to an empty editor.
    private var isFirstRun: Bool { store.section == .mine && store.shortcuts.isEmpty }

    var body: some View {
        @Bindable var store = store
        Group {
            if windowStyle == "terminal" {
                TerminalWindow()
            } else if isFirstRun {
                NavigationSplitView(columnVisibility: $columns) {
                    sidebar
                } detail: {
                    FirstRunView()
                        .navigationTitle(store.section.title)
                        .toolbar {
                            ToolbarItem {
                                Button { store.startCreating() } label: { Label("New Shortcut", systemImage: "plus") }
                                    .help("New Shortcut (⌘N)")
                            }
                        }
                }
            } else {
                threeColumns
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Look", selection: $windowStyle) {
                    Label("Standard", systemImage: "sidebar.left").tag("standard")
                    Label("Terminal", systemImage: "terminal").tag("terminal")
                }
                .pickerStyle(.segmented)
                .help("Standard, or a terminal style window with a folder tree and tabs")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showScript = true } label: { Label("View Script", systemImage: "doc.text.magnifyingglass") }
                    .help("Show the generated shell script")
            }
        }
        .onChange(of: store.groups) { _, groups in
            // The picked group is gone (its last shortcut moved or was deleted): show everything again.
            if let group = store.groupFilter, !groups.contains(group) { store.groupFilter = nil }
        }
        .sheet(item: $store.groupSheet) { request in
            GroupSheet(editing: request.editing) { name in
                if let id = request.moving { store.setGroup(name, for: id) }
            }
            .environment(store)
        }
        .confirmationDialog("Delete the group “\(store.deletingGroup ?? "")”?",
                            isPresented: Binding(get: { store.deletingGroup != nil }, set: { if !$0 { store.deletingGroup = nil } })) {
            Button("Delete Group", role: .destructive) { if let g = store.deletingGroup { store.deleteGroup(g) } }
        } message: {
            Text("Its shortcuts stay, without a group.")
        }
        .sheet(isPresented: $showScript) { ScriptPreview() }
        .sheet(isPresented: $store.isCreating) { NewShortcutSheet().environment(store) }
    }

    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(
            get: {
                if store.section == .mine, let group = store.groupFilter { return .group(group) }
                return .section(store.section)
            },
            set: { item in
                switch item {
                case .section(let section): store.groupFilter = nil; store.section = section
                case .group(let group): store.groupFilter = group; store.section = .mine
                case nil: break
                }
            }
        )
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            ForEach(AppSection.allCases) { section in
                Label(section.title, systemImage: section.symbol)
                    .badge(badge(for: section))
                    .tag(SidebarItem.section(section))
            }
            Section {
                ForEach(store.groups, id: \.self) { group in
                    Label {
                        Text(group)
                    } icon: {
                        Image(systemName: "folder.fill").foregroundStyle(store.color(ofGroup: group).color)
                    }
                    .badge(store.shortcuts.filter { $0.group == group }.count)
                    .tag(SidebarItem.group(group))
                    .contextMenu { GroupMenu(group: group) }
                }
                .onMove { store.moveGroups(from: $0, to: $1) }
            } header: {
                GroupsHeader()
            }
        }
        .safeAreaInset(edge: .bottom) { StatusPanel() }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
    }

    private var threeColumns: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebar
        } content: {
            Group {
                switch store.section {
                case .mine: MyShortcutsList(search: search)
                case .ideas: IdeasList(topic: $ideaTopic)
                case .basics: BasicsList(search: search, selection: $basicSelection)
                case .found: FoundList(search: search, selection: $foundSelection)
                }
            }
            .navigationTitle(store.section == .mine ? (store.groupFilter ?? store.section.title) : store.section.title)
            .navigationSubtitle(store.section == .mine ? mineSubtitle : store.section.subtitle)
            .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
        } detail: {
            detail
                .toolbar { searchToolbar }
        }
        .onChange(of: store.section) { search = "" }
    }

    @ViewBuilder private var detail: some View {
        switch store.section {
        case .mine:
            if let id = store.selection, store.binding(for: id) != nil {
                ShortcutEditor(id: id).id(id)
            } else {
                ContentUnavailableView("Select a Shortcut", systemImage: "terminal",
                                       description: Text("Pick one from the list, press ⌘N, or grab something from Ideas."))
            }
        case .ideas:
            IdeaCards(topic: ideaTopic, search: search)
        case .basics:
            if let id = basicSelection, let item = store.allBasics.first(where: { $0.id == id }) {
                BasicDetail(item: item)
            } else {
                ContentUnavailableView("Learn the Basics", systemImage: "book",
                                       description: Text("Commands and keyboard tricks that already work in your terminal, plus every command installed on this Mac."))
            }
        case .found:
            if let id = foundSelection, let item = store.found.first(where: { $0.id == id }) {
                FoundDetail(item: item)
            } else {
                ContentUnavailableView("Your Existing Shortcuts", systemImage: "magnifyingglass",
                                       description: Text("Aliases and functions found in your shell files. Import them to manage them here."))
            }
        }
    }

    /// The run button, a space, and search at the right edge, like the system search used to sit. The system
    /// search field (.searchable) folded into a button whenever the toolbar was short of space for a moment,
    /// and the run button used to leave with the selection, so the search field moved.
    @ToolbarContentBuilder private var searchToolbar: some ToolbarContent {
        if #available(macOS 26, *) {
            if store.section == .mine {
                ToolbarItem { RunButton() }
            }
            ToolbarSpacer(.flexible)
            ToolbarItem { ToolbarSearchField(text: $search, prompt: "Search \(store.section.title)") }
                .sharedBackgroundVisibility(.hidden) // it has a frame of its own
        } else {
            ToolbarItemGroup {
                if store.section == .mine { RunButton() }
                Spacer()
                ToolbarSearchField(text: $search, prompt: "Search \(store.section.title)")
            }
        }
    }

    /// "8 shortcuts · 7 on"
    private var mineSubtitle: String {
        let all = store.shortcuts.filter { store.groupFilter == nil || $0.group == store.groupFilter }
        let on = all.filter(\.isEnabled).count
        return "\(all.count) shortcut\(all.count == 1 ? "" : "s") · \(on) on"
    }

    private func badge(for section: AppSection) -> Int {
        switch section {
        case .mine: store.shortcuts.count
        case .found: store.found.filter { !store.hasShortcut(named: $0.name) }.count
        case .ideas: store.ideas.count
        case .basics: Catalog.basics.count + store.installedCommands.filter(\.hasManual).count
        }
    }
}

// MARK: - My Shortcuts

struct MyShortcutsList: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let search: String


    private var filtered: [Shortcut] {
        let shown = store.shortcuts.filter { store.groupFilter == nil || $0.group == store.groupFilter }
        guard !search.isEmpty else { return shown }
        return shown.filter {
            $0.name.localizedCaseInsensitiveContains(search)
                || $0.subtitle.localizedCaseInsensitiveContains(search)
                || $0.note.localizedCaseInsensitiveContains(search)
                || $0.command.localizedCaseInsensitiveContains(search)
                || $0.group.localizedCaseInsensitiveContains(search)
        }
    }

    private func keepSelectionVisible() {
        let ids = filtered.map(\.id)
        if let id = store.selection, ids.contains(id) { return }
        store.selection = ids.first
    }

    var body: some View {
        @Bindable var store = store
        let list = filtered
        List(selection: $store.selection) {
            if store.groups.isEmpty {
                rows(list, group: "")
            } else {
                ForEach([""] + store.groups, id: \.self) { group in
                    let items = list.filter { $0.group == group }
                    if !items.isEmpty {
                        Section {
                            rows(items, group: group)
                        } header: {
                            header(group)
                        }
                    }
                }
            }
        }
        .onDeleteCommand { if let id = store.selection { store.delete(id, undoManager: undoManager) } }
        // Keep the editor on something you can see: picking a group or searching selects its first shortcut.
        .onChange(of: store.groupFilter, initial: true) { keepSelectionVisible() }
        .onChange(of: search) { keepSelectionVisible() }
        .toolbar {
            ToolbarItem {
                Button { store.startCreating() } label: { Label("New Shortcut", systemImage: "plus") }
                    .help("New Shortcut (⌘N)")
            }
        }
        .overlay {
            // A group you made that has nothing in it yet.
            if let group = store.groupFilter, list.isEmpty, search.isEmpty {
                ContentUnavailableView {
                    Label("Nothing in \(group) yet", systemImage: "folder")
                } description: {
                    Text("Make a shortcut here, or right-click one and choose Move to Group.")
                } actions: {
                    Button("New Shortcut in \(group)") { store.startCreating() }
                }
            }
        }
    }

    private func rows(_ items: [Shortcut], group: String) -> some View {
        ForEach(items) { shortcut in
            ShortcutRow(shortcut: shortcut)
                .tag(shortcut.id)
                .contextMenu { menu(for: shortcut) }
        }
        .onMove(perform: search.isEmpty ? { store.move(in: group, from: $0, to: $1) } : nil)
    }

    private func header(_ group: String) -> some View {
        HStack(spacing: 6) {
            // The group's name in its color, so the list matches the tiles below it.
            Text(group.isEmpty ? "No Group" : group)
                .foregroundStyle(group.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(store.color(ofGroup: group).color))
            Spacer()
            Text("\(store.shortcuts.filter { $0.group == group }.count)")
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .contextMenu {
            if !group.isEmpty { GroupMenu(group: group) }
        }
    }

    @ViewBuilder private func menu(for shortcut: Shortcut) -> some View {
        Button("Run in \(TerminalApp.current.title)") { Runner.run(shortcut, store: store) }
        Divider()
        Menu("Move to Group") {
            ForEach(store.groups.filter { $0 != shortcut.group }, id: \.self) { group in
                Button {
                    store.setGroup(group, for: shortcut.id)
                } label: {
                    Label { Text(group) } icon: { Image(nsImage: store.color(ofGroup: group).dot) }
                }
            }
            if !store.groups.filter({ $0 != shortcut.group }).isEmpty { Divider() }
            Button("New Group…") { store.groupSheet = GroupSheetRequest(moving: shortcut.id) }
            if !shortcut.group.isEmpty {
                Button("Remove from Group") { store.setGroup("", for: shortcut.id) }
            }
        }
        Button("Duplicate") { store.duplicate(shortcut.id) }
        Button(shortcut.isEnabled ? "Disable" : "Enable") {
            var s = shortcut; s.isEnabled.toggle(); store.update(s)
        }
        Divider()
        Button("Delete", role: .destructive) { store.delete(shortcut.id, undoManager: undoManager) }
    }
}

/// "Groups" over the sidebar's groups, with a small + lined up with the counts below it.
struct GroupsHeader: View {
    @Environment(ShortcutStore.self) private var store
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Text("Groups")
            Spacer()
            Button {
                store.groupSheet = GroupSheetRequest()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hovering ? .primary : .secondary)
                    .frame(width: 20, height: 18)
                    .background(hovering ? Color.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 4))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("New Group (⇧⌘N)")
            .accessibilityLabel("New Group")
        }
        // Lines the + up with the counts in the rows below.
        .padding(.trailing, 9)
        .contextMenu { Button("New Group…") { store.groupSheet = GroupSheetRequest() } }
    }
}

/// What a group's right-click menu offers, in the sidebar and in the list.
struct GroupMenu: View {
    @Environment(ShortcutStore.self) private var store
    let group: String

    var body: some View {
        Button("Edit Group…") { store.groupSheet = GroupSheetRequest(editing: group) }
        Menu("Color") {
            ForEach(GroupColor.allCases) { color in
                Button {
                    store.setColor(color, ofGroup: group)
                } label: {
                    Label { Text(color.title) } icon: { Image(nsImage: color.dot) }
                }
            }
            Divider()
            Button("Custom…") { store.groupSheet = GroupSheetRequest(editing: group) }
        }
        Divider()
        Button("Delete Group…") { store.deletingGroup = group }
    }
}

struct ShortcutRow: View {
    @Environment(ShortcutStore.self) private var store
    let shortcut: Shortcut

    var body: some View {
        let validation = ShellGenerator.validate(shortcut, among: store.shortcuts)
        HStack(spacing: 10) {
            ShortcutIcon(shortcut: shortcut, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(shortcut.name.isEmpty ? "untitled" : shortcut.name)
                    .font(.system(.body, design: .monospaced).weight(.medium))
                Text(shortcut.note.isEmpty ? shortcut.subtitle : shortcut.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if !shortcut.isEnabled {
                Text("Off")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
            } else if validation.isError {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help(validation.message ?? "")
            }
        }
        .opacity(shortcut.isEnabled ? 1 : 0.55)
        .padding(.vertical, 3)
    }
}

struct ShortcutIcon: View {
    @Environment(ShortcutStore.self) private var store
    let shortcut: Shortcut
    var size: CGFloat = 32

    var body: some View {
        Group {
            if shortcut.kind == .openApp, !shortcut.appPath.isEmpty,
               FileManager.default.fileExists(atPath: shortcut.appPath) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: shortcut.appPath))
                    .resizable()
                    .interpolation(.high)
            } else {
                SymbolTile(symbol: shortcut.kind.symbol, color: color, size: size)
            }
        }
        .frame(width: size, height: size)
    }

    /// The group's color, so a group's shortcuts look alike. Without a group, the kind's color.
    private var color: Color {
        shortcut.group.isEmpty ? shortcut.kind.color : store.color(ofGroup: shortcut.group).color
    }
}

struct SymbolTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 32

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22)
            .fill(color.gradient)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(size * 0.06)
            .frame(width: size, height: size)
    }
}

// MARK: - Status panel at the bottom of the sidebar

struct StatusPanel: View {
    @Environment(ShortcutStore.self) private var store

    private var preferred: ShellKind { ShellKind.defaultShell ?? .zsh }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let update = UpdateChecker.shared.available {
                Button {
                    UpdateChecker.shared.showUpdateAlert()
                } label: {
                    Label("Shelfie \(update.version) is available", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.link)
                .help("See how to update")
            }
            if let message = store.message {
                Label(message, systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            if let error = store.loadError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
            }
            if let error = store.lastError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
            }
            if let syntax = store.syntaxError {
                Label("Script problem: \(syntax)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .lineLimit(4)
            }
            if store.connectedShells.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Not connected yet", systemImage: "bolt.horizontal.circle")
                        .font(.callout.weight(.semibold))
                    Text("Connect your shell once so new terminals load your shortcuts.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Connect \(preferred.title)") { store.connect(preferred) }
                            .controlSize(.small)
                            .help("Adds one line to \(preferred.displayConfigPath). A backup is made first.")
                        SettingsLink { Text("Other shells") }
                            .controlSize(.small)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Active in \(ShellKind.allCases.filter { store.connectedShells.contains($0) }.map(\.title).joined(separator: ", "))")
                    Spacer()
                    Button {
                        let shell = store.connectedShells.contains(preferred) ? preferred : store.connectedShells.first!
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(shell.reloadCommand, forType: .string)
                        store.flash("Copied “\(shell.reloadCommand)”")
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Copy the command that reloads shortcuts in an open terminal")
                }
            }
        }
        .font(.caption)
        .animation(.default, value: store.message)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

// MARK: - Script preview

struct ScriptPreview: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var fish = false

    private var url: URL { fish ? ShellKind.fishScriptURL : ShellKind.posixScriptURL }
    private var script: String { fish ? store.generatedFishScript : store.generatedScript }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Generated Script").font(.title2.bold())
                    Text(url.path).font(.caption).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Picker("Shell", selection: $fish) {
                    Text("zsh and bash").tag(false)
                    Text("fish").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ScrollView([.vertical, .horizontal]) {
                Text(script)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator))
            HStack {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                .disabled(!FileManager.default.fileExists(atPath: url.path))
                CopyButton(text: script, label: "Copy")
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 680, height: 540)
    }
}

// MARK: - Small shared pieces

struct CopyButton: View {
    let text: String
    var label: String?
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
        } label: {
            if let label {
                Label(copied ? "Copied" : label, systemImage: copied ? "checkmark" : "doc.on.doc")
            } else {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
        }
        .help("Copy")
    }
}

struct CodeBlock: View {
    let code: String
    var copyable = true

    var body: some View {
        HStack(alignment: .top) {
            Text(code)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copyable {
                CopyButton(text: code).buttonStyle(.borderless)
            }
        }
        .padding(10)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator.opacity(0.6)))
    }
}
