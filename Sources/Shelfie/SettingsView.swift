import SwiftUI
import UniformTypeIdentifiers

enum Prefs {
    static let showInMenuBar = "showInMenuBar"
    static let hideDockIcon = "hideDockIcon"
    static let terminalApp = "terminalApp"
    static let menuClickRuns = "menuClickRuns"
    static let checkForUpdates = "checkForUpdates"
    static let quickLaunchHotKey = "quickLaunchHotKey"

    @MainActor
    static func applyDockPolicy() {
        let d = UserDefaults.standard
        let hide = d.bool(forKey: showInMenuBar) && d.bool(forKey: hideDockIcon)
        NSApplication.shared.setActivationPolicy(hide ? .accessory : .regular)
    }
}

/// Settings, as tabs like other Mac apps: General, Shells, Menu Bar, Data and About.
struct SettingsView: View {
    @Environment(ShortcutStore.self) private var store
    @AppStorage("settingsTab") private var tab = "general"
    @State private var confirmDisconnect: ShellKind?

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")
            ShellsSettings(confirmDisconnect: $confirmDisconnect)
                .tabItem { Label("Shells", systemImage: "terminal") }
                .tag("shells")
            MenuBarSettings()
                .tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }
                .tag("menubar")
            DataSettings()
                .tabItem { Label("Data", systemImage: "externaldrive") }
                .tag("data")
            AboutSettings()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag("about")
        }
        .frame(width: 540)
        .onAppear { store.refreshConnections() }
        .confirmationDialog("Disconnect \(confirmDisconnect?.title ?? "")?",
                            isPresented: Binding(get: { confirmDisconnect != nil }, set: { if !$0 { confirmDisconnect = nil } }),
                            presenting: confirmDisconnect) { shell in
            Button("Disconnect", role: .destructive) { store.disconnect(shell) }
        } message: { shell in
            Text(shell == .fish
                 ? "Removes \(shell.displayConfigPath)."
                 : "Removes the line the app added to \(shell.displayConfigPath). Your shortcuts stay saved in the app.")
        }
    }
}

/// A row label with a colored symbol tile in front, like System Settings.
private struct SettingLabel: View {
    let title: String
    let symbol: String
    let color: Color
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            SymbolTile(symbol: symbol, color: color, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct GeneralSettings: View {
    @AppStorage(Prefs.terminalApp) private var terminalApp = TerminalApp.terminal.rawValue
    @AppStorage(Prefs.checkForUpdates) private var checkForUpdates = true

    var body: some View {
        Form {
            Section {
                Picker(selection: $terminalApp) {
                    ForEach(TerminalApp.allCases) { app in
                        Text(app.isInstalled ? app.title : "\(app.title) (not installed)").tag(app.rawValue)
                    }
                } label: {
                    SettingLabel(title: "Run shortcuts in", symbol: "apple.terminal", color: .gray,
                                 detail: "Commands and folders open in a new window of this app")
                }
            } footer: {
                Text("The first time, macOS asks if Shelfie may control it.").foregroundStyle(.secondary)
            }
            Section {
                Toggle(isOn: $checkForUpdates) {
                    SettingLabel(title: "Check for new versions", symbol: "arrow.down.circle", color: .blue,
                                 detail: "Once a day, only asks GitHub for the newest release")
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct ShellsSettings: View {
    @Environment(ShortcutStore.self) private var store
    @Binding var confirmDisconnect: ShellKind?

    var body: some View {
        Form {
            Section {
                ForEach(ShellKind.allCases) { shell in
                    ShellRow(shell: shell, confirmDisconnect: $confirmDisconnect)
                }
            } header: {
                Text("Where your shortcuts work")
            } footer: {
                Text("zsh and bash get one line in their config file, and a backup is made first. fish loads the shortcuts from its conf.d folder by itself.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct MenuBarSettings: View {
    @AppStorage(Prefs.showInMenuBar) private var showInMenuBar = false
    @AppStorage(Prefs.hideDockIcon) private var hideDockIcon = false
    @AppStorage(Prefs.menuClickRuns) private var menuClickRuns = true
    @AppStorage(Prefs.quickLaunchHotKey) private var quickLaunchHotKey = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $showInMenuBar) {
                    SettingLabel(title: "Show shortcuts in the menu bar", symbol: "menubar.arrow.up.rectangle", color: .purple,
                                 detail: "Search and run them from any app")
                }
            }
            Section {
                Picker(selection: $menuClickRuns) {
                    Text("Runs it").tag(true)
                    Text("Copies its name").tag(false)
                } label: {
                    SettingLabel(title: "Clicking a shortcut", symbol: "cursorarrow.click", color: .orange)
                }
                Toggle(isOn: $quickLaunchHotKey) {
                    SettingLabel(title: "Open with \(QuickLaunchHotKey.label)", symbol: "command", color: .teal,
                                 detail: "From any app. Xcode uses it for Save All, turn it off if that bothers you")
                }
                Toggle(isOn: $hideDockIcon) {
                    SettingLabel(title: "Hide the Dock icon", symbol: "dock.rectangle", color: .gray,
                                 detail: "Shelfie then only lives in the menu bar")
                }
            }
            .disabled(!showInMenuBar)
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: showInMenuBar) { Prefs.applyDockPolicy(); QuickLaunchHotKey.update() }
        .onChange(of: quickLaunchHotKey) { QuickLaunchHotKey.update() }
        .onChange(of: hideDockIcon) { Prefs.applyDockPolicy() }
    }
}

struct DataSettings: View {
    @Environment(ShortcutStore.self) private var store

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Button("Export…") { exportShortcuts(store) }
                } label: {
                    SettingLabel(title: "Export", symbol: "square.and.arrow.up", color: .blue,
                                 detail: "A file to back up your shortcuts or move them to another Mac")
                }
                LabeledContent {
                    Button("Import…") { importShortcuts(store) }
                } label: {
                    SettingLabel(title: "Import", symbol: "square.and.arrow.down", color: .green,
                                 detail: "Shows what's in the file before anything goes live")
                }
                LabeledContent {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ShortcutStore.dataURL]) }
                } label: {
                    SettingLabel(title: "Data folder", symbol: "folder", color: .orange,
                                 detail: "Where Shelfie keeps shortcuts.json")
                }
            } footer: {
                Text("\(store.shortcuts.count) shortcut\(store.shortcuts.count == 1 ? "" : "s") in \(store.groups.count) group\(store.groups.count == 1 ? "" : "s"). To use them on Linux, see the docs.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            VStack(spacing: 4) {
                Text("Shelfie").font(.title.weight(.bold))
                Text("Version \(UpdateChecker.shared.currentVersion)").foregroundStyle(.secondary)
            }
            Text("Shortcuts for the terminal, made for everyone who forgets.")
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Check for Updates") { UpdateChecker.shared.checkNow() }
                    .disabled(UpdateChecker.shared.isChecking)
                Link("Website", destination: URL(string: "https://zeaiso.github.io/shelfie/")!)
                Link("GitHub", destination: URL(string: "https://github.com/zeaiso/shelfie")!)
            }
            .buttonStyle(.bordered)
            Text("Free and open source, MIT license.")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

private struct ShellRow: View {
    @Environment(ShortcutStore.self) private var store
    let shell: ShellKind
    @Binding var confirmDisconnect: ShellKind?

    var body: some View {
        let connected = store.connectedShells.contains(shell)
        HStack(spacing: 10) {
            SymbolTile(symbol: "terminal", color: connected ? .green : .gray, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(shell.title).font(.body.weight(.medium))
                    if ShellKind.defaultShell == shell {
                        Text("your default")
                            .font(.caption2)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text(shell.isAvailable ? shell.displayConfigPath : "Not installed on this Mac")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if connected {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .labelStyle(.titleAndIcon)
                Button("Disconnect") { confirmDisconnect = shell }
            } else {
                Button("Connect") { store.connect(shell) }
                    .disabled(!shell.isAvailable)
            }
        }
    }
}

// MARK: - Export and import panels, shared by Settings and the File menu

@MainActor
func exportShortcuts(_ store: ShortcutStore) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "shelfie-shortcuts.json"
    panel.prompt = "Export"
    if panel.runModal() == .OK, let url = panel.url { store.export(to: url) }
}

@MainActor
func importShortcuts(_ store: ShortcutStore) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.prompt = "Import"
    guard panel.runModal() == .OK, let url = panel.url, let plan = store.prepareImport(from: url) else { return }
    guard !plan.toAdd.isEmpty else {
        store.flash("Nothing new to import")
        return
    }
    // Imported shortcuts go live in every new terminal, so show what's in the file first.
    let alert = NSAlert()
    alert.messageText = "Import \(plan.toAdd.count) shortcut\(plan.toAdd.count == 1 ? "" : "s")?"
    alert.informativeText = plan.summary()
    alert.alertStyle = plan.overrides.isEmpty ? .informational : .warning
    alert.addButton(withTitle: "Import")
    alert.addButton(withTitle: "Cancel")
    if alert.runModal() == .alertFirstButtonReturn { store.apply(plan) }
}
