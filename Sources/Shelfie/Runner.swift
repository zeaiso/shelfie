import AppKit

/// The terminal app shortcuts run in when started from the menu bar or the editor.
enum TerminalApp: String, CaseIterable, Identifiable {
    case terminal, iterm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .terminal: "Terminal"
        case .iterm: "iTerm"
        }
    }

    var url: URL? {
        switch self {
        case .terminal:
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        case .iterm:
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.googlecode.iterm2")
        }
    }

    var isInstalled: Bool { url != nil }

    static var current: TerminalApp {
        let saved = TerminalApp(rawValue: UserDefaults.standard.string(forKey: Prefs.terminalApp) ?? "") ?? .terminal
        return saved.isInstalled ? saved : .terminal
    }

    /// AppleScript that opens a new window and types the command into it.
    func script(running command: String) -> String {
        let text = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        switch self {
        case .terminal:
            return """
            tell application "Terminal"
                activate
                do script "\(text)"
            end tell
            """
        case .iterm:
            return """
            tell application "iTerm"
                activate
                set newWindow to (create window with default profile)
                tell current session of newWindow to write text "\(text)"
            end tell
            """
        }
    }
}

@MainActor
enum Runner {
    /// Runs a shortcut the way it makes sense for its kind:
    /// apps just open, folders open in a new terminal window, commands run in a new terminal window.
    static func run(_ shortcut: Shortcut, store: ShortcutStore) {
        switch shortcut.kind {
        case .openApp:
            guard FileManager.default.fileExists(atPath: shortcut.appPath) else {
                return fail("The app for “\(shortcut.name)” can't be found.", store)
            }
            open(shortcut, with: [], store: store)

        case .goToFolder:
            let path = (shortcut.folderPath as NSString).expandingTildeInPath
            let terminal = TerminalApp.current
            let app = terminal.url
            if let problem = folderProblem(shortcut, folderExists: FileManager.default.fileExists(atPath: path),
                                           terminal: terminal, terminalFound: app != nil) {
                return fail(problem, store)
            }
            let folder = URL(fileURLWithPath: path)
            if shortcut.folderAction != .finder, let app {
                NSWorkspace.shared.open([folder], withApplicationAt: app,
                                        configuration: NSWorkspace.OpenConfiguration())
            }
            if shortcut.folderAction != .terminal {
                NSWorkspace.shared.open(folder)
            }

        case .command:
            // Save first so the new window loads the latest version. If a shell is connected and the shell file
            // was written, type the shortcut's name so it runs exactly like you'd type it. Otherwise type the
            // command itself: a file that wasn't written (failed read, disk error) could hold an older version.
            let written = store.saveNow()
            let usable = !store.connectedShells.isEmpty && written && shortcut.isEnabled
                && !ShellGenerator.validate(shortcut, among: store.shortcuts).isError
            let text = usable ? shortcut.name : shortcut.command
            runInTerminal(text, store: store)
        }
    }

    /// Opens an app shortcut's app, with folders or files if there are any (like `phpstorm ~/Projects/site`).
    static func open(_ shortcut: Shortcut, with items: [URL], store: ShortcutStore) {
        let app = URL(fileURLWithPath: shortcut.appPath)
        guard FileManager.default.fileExists(atPath: shortcut.appPath) else {
            return fail("The app for “\(shortcut.name)” can't be found.", store)
        }
        if items.isEmpty {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(items, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// What stops a folder shortcut from running, or nil if nothing does.
    /// The terminal app only matters when the folder opens in it, not for Finder only.
    nonisolated static func folderProblem(_ shortcut: Shortcut, folderExists: Bool,
                                          terminal: TerminalApp, terminalFound: Bool) -> String? {
        if !folderExists {
            return "The folder for “\(shortcut.name)” doesn't exist."
        }
        if shortcut.folderAction != .finder && !terminalFound {
            return "\(terminal.title) can't be found."
        }
        return nil
    }

    static func runInTerminal(_ command: String, store: ShortcutStore) {
        var error: NSDictionary?
        NSAppleScript(source: TerminalApp.current.script(running: command))?.executeAndReturnError(&error)
        guard let error else { return }
        let code = error[NSAppleScript.errorNumber] as? Int ?? 0
        if code == -1743 {
            let alert = NSAlert()
            alert.messageText = "Allow Shelfie to use \(TerminalApp.current.title)"
            alert.informativeText = "To run shortcuts, turn on \(TerminalApp.current.title) for Shelfie in System Settings › Privacy & Security › Automation."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                NSWorkspace.shared.open(url)
            }
        } else if code != -128 { // -128 means the user cancelled
            fail(error[NSAppleScript.errorMessage] as? String ?? "Couldn't run the shortcut.", store)
        }
    }

    private static func fail(_ message: String, _ store: ShortcutStore) {
        NSSound.beep()
        store.lastError = message
    }
}
