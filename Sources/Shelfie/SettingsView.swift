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

struct SettingsView: View {
    @Environment(ShortcutStore.self) private var store
    @AppStorage(Prefs.showInMenuBar) private var showInMenuBar = false
    @AppStorage(Prefs.hideDockIcon) private var hideDockIcon = false
    @AppStorage(Prefs.terminalApp) private var terminalApp = TerminalApp.terminal.rawValue
    @AppStorage(Prefs.menuClickRuns) private var menuClickRuns = true
    @AppStorage(Prefs.checkForUpdates) private var checkForUpdates = true
    @AppStorage(Prefs.quickLaunchHotKey) private var quickLaunchHotKey = true
    @State private var confirmDisconnect: ShellKind?

    var body: some View {
        Form {
            Section {
                ForEach(ShellKind.allCases) { shell in
                    ShellRow(shell: shell, confirmDisconnect: $confirmDisconnect)
                }
            } header: {
                Text("Shells")
            } footer: {
                Text("zsh and bash get one line in their config file, and a backup is made first. fish loads the shortcuts from its conf.d folder automatically.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Run shortcuts in", selection: $terminalApp) {
                    ForEach(TerminalApp.allCases) { app in
                        Text(app.isInstalled ? app.title : "\(app.title) (not installed)")
                            .tag(app.rawValue)
                    }
                }
            } header: {
                Text("Running shortcuts")
            } footer: {
                Text("Commands run in a new window of this app. Folders open there too. The first time, macOS asks if Shelfie may control it.")
                    .foregroundStyle(.secondary)
            }

            Section("Menu bar") {
                Toggle("Show shortcuts in the menu bar", isOn: $showInMenuBar)
                Picker("Clicking a shortcut", selection: $menuClickRuns) {
                    Text("Runs it").tag(true)
                    Text("Copies its name").tag(false)
                }
                .disabled(!showInMenuBar)
                Toggle("Open it with \(QuickLaunchHotKey.label) from any app", isOn: $quickLaunchHotKey)
                    .disabled(!showInMenuBar)
                    .help("Some apps use \(QuickLaunchHotKey.label) themselves, Xcode for Save All. Turn this off to leave it to them.")
                Toggle("Hide the Dock icon", isOn: $hideDockIcon)
                    .disabled(!showInMenuBar)
                    .help("The app then only lives in the menu bar")
            }

            Section {
                Toggle("Check for new versions once a day", isOn: $checkForUpdates)
                HStack {
                    Text("You have Shelfie \(UpdateChecker.shared.currentVersion)")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check Now") { UpdateChecker.shared.checkNow() }
                        .disabled(UpdateChecker.shared.isChecking)
                }
            } header: {
                Text("Updates")
            } footer: {
                Text("Shelfie only asks GitHub for its newest release. Nothing about you or your shortcuts is sent.")
                    .foregroundStyle(.secondary)
            }

            Section("Your shortcuts") {
                HStack {
                    Button("Export…") { exportShortcuts(store) }
                    Button("Import…") { importShortcuts(store) }
                    Spacer()
                    Button("Show Data Folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([ShortcutStore.dataURL])
                    }
                }
                Text("Export to a file to back up your shortcuts or move them to another Mac. To use them on Linux, see the docs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { store.refreshConnections() }
        .onChange(of: showInMenuBar) { Prefs.applyDockPolicy(); QuickLaunchHotKey.update() }
        .onChange(of: quickLaunchHotKey) { QuickLaunchHotKey.update() }
        .onChange(of: hideDockIcon) { Prefs.applyDockPolicy() }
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

private struct ShellRow: View {
    @Environment(ShortcutStore.self) private var store
    let shell: ShellKind
    @Binding var confirmDisconnect: ShellKind?

    var body: some View {
        let connected = store.connectedShells.contains(shell)
        HStack {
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
