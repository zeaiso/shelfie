import SwiftUI

@main
struct ShelfieApp: App {
    @State private var store = ShortcutStore.shared
    @AppStorage(Prefs.showInMenuBar) private var showInMenuBar = false
    @AppStorage(Prefs.quickLaunchHotKey) private var quickLaunchHotKey = true
    @AppStorage(Prefs.hideDockIcon) private var hideDockIcon = false

    init() {
        // Needed when launched as a bare binary (swift run). Inside the .app bundle it's harmless.
        Prefs.applyDockPolicy()
        QuickLaunchHotKey.update()
    }

    var body: some Scene {
        Window("Shelfie", id: "main") {
            ContentView()
                .environment(store)
                .buttonBorderShape(.roundedRectangle(radius: Corner.radius))
                .frame(minWidth: 1000, minHeight: 620)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                    UpdateChecker.shared.checkIfDue()
                }
        }
        .defaultSize(width: 1280, height: 800)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { UpdateChecker.shared.checkNow() }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Shortcut…") { store.startCreating() }
                    .keyboardShortcut("n")
                Button("New Group…") { store.section = .mine; store.groupSheet = GroupSheetRequest() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Duplicate Shortcut") {
                    if let id = store.selection { store.duplicate(id) }
                }
                .keyboardShortcut("d")
                .disabled(store.selection == nil || store.section != .mine)
            }
            CommandGroup(replacing: .importExport) {
                Button("Import Shortcuts…") { importShortcuts(store) }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Export Shortcuts…") { exportShortcuts(store) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }
            CommandMenu("Go") {
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { store.section = section }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }

        Settings {
            SettingsView()
                .environment(store)
                .buttonBorderShape(.roundedRectangle(radius: Corner.radius))
        }

        MenuBarExtra("Shelfie", systemImage: "terminal", isInserted: $showInMenuBar) {
            MenuBarCompanion()
                .environment(store)
                .buttonBorderShape(.roundedRectangle(radius: Corner.radius))
        }
        .menuBarExtraStyle(.window)
        // Also when the icon is ⌘-dragged out of the menu bar, not only from Settings.
        .onChange(of: showInMenuBar) { Prefs.applyDockPolicy(); QuickLaunchHotKey.update() }
        .onChange(of: quickLaunchHotKey) { QuickLaunchHotKey.update() }
        .onChange(of: hideDockIcon) { Prefs.applyDockPolicy() }
    }
}
