import SwiftUI
import UserNotifications

/// The menu bar window: a quick launcher. Search first, shortcuts grouped by their color,
/// the arrow keys move, Return runs, ⌘C copies the name. Each row says where it will run.
struct MenuBarCompanion: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.menuClickRuns) private var clickRuns = true
    @State private var search = ""
    @State private var selected: Shortcut.ID?
    @FocusState private var searchFocused: Bool

    /// Groups in the list's order, "no group" first, each with its matching shortcuts.
    private var sections: [(group: String, items: [Shortcut])] {
        let matches = store.shortcuts.filter { s in
            s.isEnabled && (search.isEmpty
                || s.name.localizedCaseInsensitiveContains(search)
                || s.note.localizedCaseInsensitiveContains(search)
                || s.group.localizedCaseInsensitiveContains(search))
        }
        return ([""] + store.groups).compactMap { group in
            let items = matches.filter { $0.group == group }
            return items.isEmpty ? nil : (group, items)
        }
    }

    var body: some View {
        let sections = sections
        let flat = sections.flatMap(\.items)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Run a shortcut…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($searchFocused)
                    .onKeyPress(.downArrow) { move(1, in: flat); return .handled }
                    .onKeyPress(.upArrow) { move(-1, in: flat); return .handled }
                    .onSubmit { if let s = flat.first(where: { $0.id == selected }) { activate(s) } }
                if QuickLaunchHotKey.isWanted {
                    Text(QuickLaunchHotKey.label)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                        .help("Opens this from any app")
                }
            }
            .padding(12)
            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if flat.isEmpty {
                            Text(store.shortcuts.isEmpty ? "No shortcuts yet" : "Nothing matches “\(search)”")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        }
                        ForEach(sections, id: \.group) { section in
                            header(section.group)
                            ForEach(section.items) { s in
                                row(s).id(s.id)
                            }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: selected) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            .frame(height: min(CGFloat(flat.count) * 40 + CGFloat(sections.count) * 24 + 20, 380))

            Divider()
            VStack(spacing: 0) {
                footerButton("New Shortcut…", key: "⌘N") { show(); store.startCreating() }
                    .keyboardShortcut("n")
                footerButton("Open Shelfie", key: "⌘O") { show() }
                    .keyboardShortcut("o")
                SettingsLink {
                    footerLabel("Settings…", key: "⌘,")
                }
                .buttonStyle(.plain)
                .keyboardShortcut(",")
                footerButton("Quit Shelfie", key: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(6)
            // ⌘C copies the selected shortcut's name, also while the search field has focus.
            Button("Copy") { if let s = flat.first(where: { $0.id == selected }) { copy(s) } }
                .keyboardShortcut("c")
                .hidden()
                .frame(width: 0, height: 0)
        }
        .frame(width: 340)
        .onAppear {
            // After the first layout: changing state during it can make SwiftUI stop the app.
            Task { @MainActor in
                search = ""
                selected = self.sections.flatMap(\.items).first?.id
                searchFocused = true
            }
        }
        .onChange(of: search) { selected = self.sections.flatMap(\.items).first?.id }
    }

    private func header(_ group: String) -> some View {
        HStack(spacing: 6) {
            if !group.isEmpty {
                Circle().fill(store.color(ofGroup: group).color).frame(width: 7, height: 7)
            }
            Text(group.isEmpty ? "No Group" : group.uppercased())
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func row(_ s: Shortcut) -> some View {
        let validation = ShellGenerator.validate(s, among: store.shortcuts)
        let isSelected = s.id == selected
        return HStack(spacing: 10) {
            ShortcutIcon(shortcut: s, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.name).font(.system(.body, design: .monospaced).weight(.medium))
                Text(validation.message ?? whatHappens(s))
                    .font(.caption)
                    .foregroundStyle(validation.message != nil && !isSelected ? AnyShapeStyle(.orange)
                                     : AnyShapeStyle(isSelected ? .white.opacity(0.8) : .secondary))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if validation.isError || (validation.message != nil && !isSelected) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else if isSelected {
                HStack(spacing: 4) {
                    keyHint(clickRuns ? "⏎ Run" : "⏎ Copy")
                    if clickRuns { keyHint("⌘C Copy") }
                }
            }
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onHover { if $0 { selected = s.id } }
        .onTapGesture { activate(s) }
        .help(s.note.isEmpty ? s.subtitle : s.note)
    }

    private func keyHint(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
    }

    private func footerButton(_ title: String, key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { footerLabel(title, key: key) }
            .buttonStyle(.plain)
    }

    private func footerLabel(_ title: String, key: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(key).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    /// Where the shortcut runs, so you know before you click.
    private func whatHappens(_ s: Shortcut) -> String {
        if !clickRuns { return "Copies “\(s.name)”" }
        let terminal = TerminalApp.current.title
        switch s.kind {
        case .openApp: return s.appName.isEmpty ? "No app selected" : "Opens \(s.appName)"
        case .goToFolder:
            switch s.folderAction {
            case .terminal: return "New \(terminal) window"
            case .finder: return "Opens in Finder"
            case .both: return "\(terminal) and Finder"
            }
        case .command: return "New \(terminal) window"
        }
    }

    private func move(_ step: Int, in flat: [Shortcut]) {
        guard !flat.isEmpty else { return }
        let index = flat.firstIndex { $0.id == selected } ?? -step
        selected = flat[min(max(index + step, 0), flat.count - 1)].id
    }

    private func activate(_ s: Shortcut) {
        if clickRuns { run(s) } else { copy(s) }
    }

    private func run(_ s: Shortcut) {
        guard !ShellGenerator.validate(s, among: store.shortcuts).isError else { NSSound.beep(); return }
        dismiss()
        Runner.run(s, store: store)
        RunNotice.post(RunNotice.text(for: s))
    }

    private func copy(_ s: Shortcut) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s.name, forType: .string)
        dismiss()
    }

    private func show() {
        dismiss()
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// A notification that confirms a run from the menu bar, since the menu closes right away.
enum RunNotice {
    /// "“serve” is running in a new Terminal window", "“here” opened in Finder".
    static func text(for s: Shortcut) -> String {
        let terminal = TerminalApp.current.title
        switch s.kind {
        case .command: return "“\(s.name)” is running in a new \(terminal) window"
        case .openApp: return "“\(s.name)” opened in \(s.appName)"
        case .goToFolder:
            switch s.folderAction {
            case .terminal: return "“\(s.name)” opened in a new \(terminal) window"
            case .finder: return "“\(s.name)” opened in Finder"
            case .both: return "“\(s.name)” opened in \(terminal) and Finder"
            }
        }
    }

    static func post(_ text: String) {
        // Notifications need a real app bundle. `swift run` has none, and asking would crash.
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Shelfie"
            content.body = text
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
