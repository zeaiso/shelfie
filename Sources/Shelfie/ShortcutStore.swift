import AppKit
import Observation

@MainActor
@Observable
final class ShortcutStore {
    /// One store for the whole app, shared by the window, the menu bar and the Shortcuts actions.
    static let shared = ShortcutStore()

    var shortcuts: [Shortcut] = [] {
        didSet { scheduleSave() }
    }
    var selection: Shortcut.ID?
    var section: AppSection = .mine
    /// The group picked in the sidebar: My Shortcuts then only lists that group.
    var groupFilter: String?
    /// Shows the sheet that asks what a new shortcut should do.
    var isCreating = false
    /// The kind the New Shortcut sheet starts with.
    var creatingKind: ShortcutKind = .command
    /// A shortcut to start the New Shortcut sheet with, from an example in Terminal Basics.
    var creatingDraft: Shortcut?
    /// Asks for a group sheet: a new group (moving a shortcut into it, if one is given) or editing one.
    var groupSheet: GroupSheetRequest?
    /// Asks to confirm deleting a group.
    var deletingGroup: String?
    var lastError: String?
    /// Set when the saved file couldn't be fully read. Stays until the next launch, unlike `lastError`.
    var loadError: String?
    var syntaxError: String?
    var message: String?
    var connectedShells: Set<ShellKind> = []
    var found: [FoundShortcut] = []
    var ideas: [Idea] = Catalog.allIdeas()
    /// Every command installed on this Mac that isn't already one of the hand written basics. Loaded in the background.
    var installedCommands: [Catalog.Basic] = []
    var allBasics: [Catalog.Basic] { Catalog.basics + installedCommands }
    /// Colors people picked for their groups. Groups without one get `GroupColor.automatic`.
    var groupColors: [String: GroupColor] = [:] {
        didSet { if persists { GroupColors.save(groupColors) } }
    }
    /// Groups people made themselves, in their order. They stay even while no shortcut is in them.
    var savedGroups: [String] = [] {
        didSet { if persists { UserDefaults.standard.set(savedGroups, forKey: GroupColors.groupsKey) } }
    }

    static let dataURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Shelfie/shortcuts.json")

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var loading = false
    /// False for stores made in tests, so they never touch the real files.
    @ObservationIgnored private var persists = true
    /// True when the saved file couldn't be read and couldn't be backed up either. Then saving would lose it.
    @ObservationIgnored private var saveBlocked = false
    /// True when the saved file couldn't be fully read. Then Shelfie leaves the file and the shell scripts alone
    /// until the user changes something: no save on launch, on quit, when connecting a shell or running a shortcut.
    @ObservationIgnored private var readFailed = false
    /// True once the user changed something since launch.
    @ObservationIgnored private var userChanged = false

    init() {
        let migrated = Migration.run()
        groupColors = GroupColors.load()
        savedGroups = UserDefaults.standard.stringArray(forKey: GroupColors.groupsKey) ?? []
        load()
        refreshConnections()
        rescan()
        loadInstalledCommands()
        if migrated {
            saveNow()
            Migration.removeOldScript()
        } else if (try? String(contentsOf: ShellKind.posixScriptURL, encoding: .utf8)) != generatedScript {
            // A new version of Shelfie may write the file a little differently: refresh it on launch.
            saveNow()
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.saveNow() }
        }
    }

    /// A store that only lives in memory: it doesn't load, save or scan anything. For tests.
    init(inMemory shortcuts: [Shortcut]) {
        persists = false
        self.shortcuts = shortcuts
    }

    func loadInstalledCommands() {
        Task.detached(priority: .utility) {
            let known = Set(Catalog.basics.compactMap { $0.kind == .key ? nil : $0.title.components(separatedBy: " ").first })
            let found = InstalledCommands.scan().filter { !known.contains($0.name) }.map(Catalog.Basic.init(installed:))
            await MainActor.run { self.installedCommands = found }
        }
    }

    // MARK: - CRUD

    func binding(for id: Shortcut.ID) -> Shortcut? {
        shortcuts.first { $0.id == id }
    }

    func update(_ shortcut: Shortcut) {
        guard let i = shortcuts.firstIndex(where: { $0.id == shortcut.id }) else { return }
        if shortcuts[i] != shortcut { shortcuts[i] = shortcut }
    }

    /// Opens the "New Shortcut" sheet, starting with the given kind.
    func startCreating(_ kind: ShortcutKind = .command) {
        creatingKind = kind
        section = .mine
        isCreating = true
    }

    func add(kind: ShortcutKind) {
        add(Shortcut.new(existing: shortcuts, kind: kind))
    }

    func add(_ shortcut: Shortcut? = nil) {
        let s = shortcut ?? Shortcut.new(existing: shortcuts)
        shortcuts.append(s)
        reveal(s)
    }

    /// Shows a shortcut in My Shortcuts, leaving a group filter it isn't in, so the list shows what the editor shows.
    func reveal(_ s: Shortcut) {
        section = .mine
        if let filter = groupFilter, filter != s.group { groupFilter = nil }
        selection = s.id
    }

    func duplicate(_ id: Shortcut.ID) {
        guard var copy = binding(for: id) else { return }
        copy.id = UUID()
        copy.name = uniqueName(copy.name + "-copy")
        add(copy)
    }

    /// Deletes the shortcut. With an undo manager, Edit > Undo puts it back.
    func delete(_ id: Shortcut.ID, undoManager: UndoManager? = nil) {
        guard let i = shortcuts.firstIndex(where: { $0.id == id }) else { return }
        let removed = shortcuts.remove(at: i)
        if selection == id {
            selection = shortcuts.indices.contains(i) ? shortcuts[i].id : shortcuts.last?.id
        }
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] store in
            MainActor.assumeIsolated { store.restore(removed, at: i, undoManager: undoManager) }
        }
        undoManager?.setActionName("Delete Shortcut")
    }

    /// Puts a deleted shortcut back at its old place and selects it. Redo deletes it again.
    func restore(_ shortcut: Shortcut, at index: Int, undoManager: UndoManager? = nil) {
        guard binding(for: shortcut.id) == nil else { return }
        shortcuts.insert(shortcut, at: min(index, shortcuts.count))
        reveal(shortcut)
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] store in
            MainActor.assumeIsolated { store.delete(shortcut.id, undoManager: undoManager) }
        }
        undoManager?.setActionName("Delete Shortcut")
    }

    func move(from source: IndexSet, to destination: Int) {
        shortcuts.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: - Groups

    /// Group names in the order they first appear, without the empty "no group".
    /// The groups people made, then any other group a shortcut is in (from an import or an idea).
    var groups: [String] {
        var seen = Set<String>()
        return (savedGroups + shortcuts.map(\.group)).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Why a name can't be a new group, or nil when it can.
    func groupNameProblem(_ name: String, renaming old: String? = nil) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "Give the group a name." }
        // Another group with this name; the group being renamed doesn't count, so "work" → "Work" is fine.
        if groups.contains(where: { $0 != old && $0.caseInsensitiveCompare(name) == .orderedSame }) {
            return "There's already a group called “\(name)”."
        }
        return nil
    }

    /// Makes a group, even before any shortcut is in it.
    @discardableResult
    func createGroup(_ name: String, color: GroupColor) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard groupNameProblem(name) == nil else { return nil }
        savedGroups.append(name)
        groupColors[name] = color
        return name
    }

    /// Removes the group. Its shortcuts stay, without a group.
    func deleteGroup(_ group: String) {
        savedGroups.removeAll { $0 == group }
        groupColors[group] = nil
        if groupFilter == group { groupFilter = nil }
        renameGroup(group, to: "")
    }

    func color(ofGroup group: String) -> GroupColor {
        groupColors[group] ?? GroupColor.automatic(for: group)
    }

    func setColor(_ color: GroupColor, ofGroup group: String) {
        guard !group.isEmpty else { return }
        groupColors[group] = color
    }

    func setGroup(_ group: String, for id: Shortcut.ID) {
        guard var s = binding(for: id) else { return }
        s.group = group.trimmingCharacters(in: .whitespacesAndNewlines)
        update(s)
    }

    /// Changes the groups' order, from the sidebar.
    func moveGroups(from source: IndexSet, to destination: Int) {
        var all = groups
        all.move(fromOffsets: source, toOffset: destination)
        savedGroups = all
    }

    func renameGroup(_ old: String, to new: String) {
        let name = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !old.isEmpty, old != name else { return }
        // The color goes with the group, unless the new name already has one of its own.
        if let color = groupColors.removeValue(forKey: old), !name.isEmpty, groupColors[name] == nil {
            groupColors[name] = color
        }
        if groupFilter == old { groupFilter = name.isEmpty ? nil : name }
        if let i = savedGroups.firstIndex(of: old) {
            if name.isEmpty || savedGroups.contains(name) { savedGroups.remove(at: i) } else { savedGroups[i] = name }
        }
        shortcuts = shortcuts.map { s in
            var s = s
            if s.group == old { s.group = name }
            return s
        }
    }

    /// Removes the group but keeps its shortcuts.
    func ungroup(_ group: String) {
        renameGroup(group, to: "")
    }

    /// Reorders inside one group of the list.
    func move(in group: String, from source: IndexSet, to destination: Int) {
        var ids = shortcuts.filter { $0.group == group }.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        var queue = ids.makeIterator()
        shortcuts = shortcuts.map { $0.group == group ? (binding(for: queue.next()!)!) : $0 }
    }

    func hasShortcut(named name: String) -> Bool {
        shortcuts.contains { $0.name == name }
    }

    func uniqueName(_ base: String) -> String {
        guard hasShortcut(named: base) else { return base }
        var n = 2
        while hasShortcut(named: "\(base)\(n)") { n += 1 }
        return "\(base)\(n)"
    }

    var generatedScript: String { ShellGenerator.script(for: shortcuts, forBash: connectedShells.contains(.bash)) }
    var generatedFishScript: String { ShellGenerator.fishScript(for: shortcuts) }

    // MARK: - Ideas and found shortcuts

    /// Adds a copy of a ready made or found shortcut. Returns false if the name is taken.
    @discardableResult
    func adopt(_ template: Shortcut, select: Bool = true) -> Bool {
        guard !hasShortcut(named: template.name) else { return false }
        var s = template
        s.id = UUID()
        shortcuts.append(s)
        if select { reveal(s) }
        return true
    }

    func rescan() {
        found = ShellScanner.scan()
    }

    func refreshIdeas() {
        ideas = Catalog.allIdeas()
    }

    func importAllFound() {
        let added = found.filter { adopt($0.asShortcut(), select: false) }.count
        flash(added == 0 ? "Nothing new to import" : "Imported \(added) shortcut\(added == 1 ? "" : "s")")
    }

    // MARK: - Export and import

    private struct ExportFile: Codable {
        var app = "Shelfie"
        var version = 1
        var shortcuts: [Shortcut]
    }

    func export(to url: URL) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(ExportFile(shortcuts: shortcuts)).write(to: url, options: .atomic)
            flash("Exported \(shortcuts.count) shortcuts")
        } catch {
            lastError = "Export failed: \(error.localizedDescription)"
        }
    }

    /// Reads a file and works out what importing it would add, without changing anything yet.
    func prepareImport(from url: URL) -> ImportPlan? {
        do {
            let data = try Data(contentsOf: url)
            let incoming: [Shortcut]
            if let file = try? JSONDecoder().decode(ExportFile.self, from: data) {
                incoming = file.shortcuts
            } else {
                incoming = try JSONDecoder().decode([Shortcut].self, from: data)
            }
            return ImportPlan(incoming: incoming, existing: shortcuts)
        } catch {
            lastError = "Import failed: this doesn't look like a Shelfie file."
            return nil
        }
    }

    /// Adds the shortcuts of a plan the user confirmed.
    func apply(_ plan: ImportPlan) {
        let new = plan.toAdd.filter { !hasShortcut(named: $0.name) }
        shortcuts.append(contentsOf: new)
        let off = new.filter { !$0.isEnabled }.count
        flash("Imported \(new.count), skipped \(plan.skipped) already there" + (off > 0 ? ", \(off) turned off" : ""))
    }

    // MARK: - Persistence

    private func load() {
        loading = true
        defer { loading = false }
        switch ShortcutFile.read(Self.dataURL) {
        case .missing:
            shortcuts = Self.starterShortcuts()
        case .shortcuts(let saved, let skipped):
            shortcuts = saved
            if skipped > 0 {
                keepCopyOfUnreadableFile("\(skipped) saved shortcut\(skipped == 1 ? "" : "s") could not be read.")
            }
        case .unreadable:
            keepCopyOfUnreadableFile("Could not read your saved shortcuts.")
        }
        selection = shortcuts.first?.id
    }

    /// Backs up a file that couldn't be fully read before anything is saved over it.
    private func keepCopyOfUnreadableFile(_ problem: String) {
        readFailed = true
        do {
            let copy = try ShortcutFile.backUp(Self.dataURL)
            loadError = "\(problem) The original file is saved at \((copy.path as NSString).abbreviatingWithTildeInPath)."
        } catch {
            saveBlocked = true
            loadError = "\(problem) Shelfie won't save changes, so the file isn't lost. Fix or move \((Self.dataURL.path as NSString).abbreviatingWithTildeInPath) and restart Shelfie."
        }
    }

    private func scheduleSave() {
        guard !loading, persists else { return }
        userChanged = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Saves the shortcuts and writes the shell scripts. Returns true only when `~/.shelfie.sh` now matches
    /// what the app shows and passes the syntax check, so running a shortcut by name runs this version.
    @discardableResult
    func saveNow() -> Bool {
        saveTask?.cancel()
        guard persists else { return false }
        guard ShortcutFile.maySave(readFailed: readFailed, backedUp: !saveBlocked, userChanged: userChanged) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: Self.dataURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(shortcuts).write(to: Self.dataURL, options: .atomic)

            // Check first and write only a script that passes, so a typo can't break every new shell.
            let script = generatedScript
            var errors: [String] = []
            for shell in [ShellKind.zsh, .bash] where connectedShells.contains(shell) || shell == .zsh {
                if let error = ShellGenerator.syntaxCheck(script, shell: shell.executable ?? "") {
                    errors.append("\(shell.title): \(error)")
                }
            }
            if errors.isEmpty {
                try script.write(to: ShellKind.posixScriptURL, atomically: true, encoding: .utf8)
            }
            if connectedShells.contains(.fish) {
                let fish = generatedFishScript
                if let exe = ShellKind.fish.executable, let error = ShellGenerator.syntaxCheck(fish, shell: exe) {
                    errors.append("fish: \(error)")
                } else {
                    try fish.write(to: ShellKind.fishScriptURL, atomically: true, encoding: .utf8)
                }
            }
            syntaxError = errors.isEmpty ? nil : errors.joined(separator: "\n") + "\nThe shell file was not updated."
            lastError = nil
            // Let Spotlight, Siri and the Shortcuts app know the list of shortcuts changed.
            ShelfiePhrases.updateAppShortcutParameters()
            return errors.isEmpty
        } catch {
            lastError = "Saving failed: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Shells

    func refreshConnections() {
        connectedShells = Set(ShellKind.allCases.filter(\.isConnected))
    }

    /// False after a failed read until the user changes something. Then nothing is saved, so the shell
    /// scripts on disk may not match the shortcuts the app shows.
    var scriptsAreCurrent: Bool {
        ShortcutFile.maySave(readFailed: readFailed, backedUp: !saveBlocked, userChanged: userChanged)
    }

    func connect(_ shell: ShellKind) {
        // Connecting fish writes the generated file right away. After a failed read that would be a reduced list.
        if shell == .fish, !scriptsAreCurrent {
            lastError = "Could not connect fish: your saved shortcuts couldn't be read. Change a shortcut or fix the file first."
            return
        }
        do {
            try shell.connect(fishScript: generatedFishScript)
            refreshConnections()
            saveNow()
            flash("Connected to \(shell.title). Open a new terminal tab to use your shortcuts.")
        } catch {
            lastError = "Could not connect \(shell.title): \(error.localizedDescription)"
        }
    }

    func disconnect(_ shell: ShellKind) {
        do {
            try shell.disconnect()
            refreshConnections()
            saveNow() // without bash, commands that only work in zsh go back into the file
            flash("Disconnected from \(shell.title)")
        } catch {
            lastError = "Could not disconnect \(shell.title): \(error.localizedDescription)"
        }
    }

    // MARK: - Messages

    func flash(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    // MARK: - Starter content

    private static func starterShortcuts() -> [Shortcut] {
        var result: [Shortcut] = []
        // Start with a shortcut for the first code editor we find.
        let editors = [("Visual Studio Code", "vscode"), ("Cursor", "cursor"), ("Zed", "zed"),
                       ("PhpStorm", "phpstorm"), ("WebStorm", "webstorm"), ("IntelliJ IDEA", "idea"),
                       ("PyCharm", "pycharm"), ("Sublime Text", "sublime"), ("Nova", "nova"), ("Xcode", "xcode")]
        if let (app, name) = editors.first(where: { AppFinder.find($0.0) != nil }), let path = AppFinder.find(app) {
            result.append(Shortcut(name: name, kind: .openApp, appPath: path,
                                   note: "Open a folder or file in \(app) (defaults to current folder)",
                                   group: "Apps"))
        }
        if let here = Catalog.ideas.first(where: { $0.shortcut.name == "here" }) {
            result.append(here.shortcut)
        }
        return result
    }
}

enum AppFinder {
    static let suggestions = [
        "PhpStorm", "WebStorm", "IntelliJ IDEA", "IntelliJ IDEA Ultimate", "PyCharm", "GoLand",
        "RubyMine", "Rider", "CLion", "DataGrip", "Fleet", "Visual Studio Code", "Cursor",
        "Zed", "Sublime Text", "Nova", "BBEdit", "Xcode", "Android Studio",
        "Tower", "Fork", "GitHub Desktop", "Sourcetree", "Sublime Merge",
        "iTerm", "Warp", "Ghostty", "TablePlus", "Postman", "Docker",
    ]

    private static var searchDirs: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["/Applications", "\(home)/Applications", "\(home)/Applications/JetBrains Toolbox",
                "/Applications/Utilities", "/System/Applications"]
    }

    static func find(_ name: String) -> String? {
        for dir in searchDirs {
            let path = "\(dir)/\(name).app"
            if FileManager.default.fileExists(atPath: path) { return path }
        }
        return nil
    }

    static func installedSuggestions() -> [(name: String, path: String)] {
        suggestions.compactMap { name in find(name).map { (name, $0) } }
    }
}
