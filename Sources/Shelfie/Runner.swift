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
    /// False when it couldn't start (the error is shown); commands run in the terminal can still fail later.
    @discardableResult
    static func run(_ shortcut: Shortcut, store: ShortcutStore) -> Bool {
        switch shortcut.kind {
        case .openApp:
            return open(shortcut, with: [], store: store)

        case .goToFolder:
            let path = (shortcut.folderPath as NSString).expandingTildeInPath
            let terminal = TerminalApp.current
            let app = terminal.url
            if let problem = folderProblem(shortcut, folderExists: FileManager.default.fileExists(atPath: path),
                                           terminal: terminal, terminalFound: app != nil) {
                fail(problem, store)
                return false
            }
            let folder = URL(fileURLWithPath: path)
            if shortcut.folderAction != .finder, let app {
                NSWorkspace.shared.open([folder], withApplicationAt: app,
                                        configuration: NSWorkspace.OpenConfiguration(),
                                        completionHandler: reportFailure(store))
            }
            if shortcut.folderAction != .terminal, !NSWorkspace.shared.open(folder) {
                fail("Couldn't open the folder for “\(shortcut.name)” in Finder.", store)
                return false
            }
            return true

        case .command:
            // Save first so the new window loads the latest version. If a shell is connected and the shell file
            // was written, type the shortcut's name so it runs exactly like you'd type it. Otherwise type the
            // command itself: a file that wasn't written (failed read, disk error) could hold an older version.
            let written = store.saveNow()
            let usable = !store.connectedShells.isEmpty && written && shortcut.isEnabled
                && !ShellGenerator.validate(shortcut, among: store.shortcuts).isError
            let text = usable ? shortcut.name : shortcut.command
            return runInTerminal(text, store: store)
        }
    }

    /// Opens an app shortcut's app, with folders or files if there are any (like `phpstorm ~/Projects/site`).
    @discardableResult
    static func open(_ shortcut: Shortcut, with items: [URL], store: ShortcutStore) -> Bool {
        let app = URL(fileURLWithPath: shortcut.appPath)
        guard !shortcut.appPath.isEmpty, FileManager.default.fileExists(atPath: shortcut.appPath) else {
            fail("The app for “\(shortcut.name)” can't be found.", store)
            return false
        }
        if let missing = items.first(where: { !FileManager.default.fileExists(atPath: $0.path) }) {
            fail("“\(missing.lastPathComponent)” doesn't exist.", store)
            return false
        }
        if items.isEmpty {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration(),
                                               completionHandler: reportFailure(store))
        } else {
            NSWorkspace.shared.open(items, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(),
                                    completionHandler: reportFailure(store))
        }
        return true
    }

    /// macOS says a moment later whether an app really opened (a damaged app passes the checks before).
    /// Then the error is shown like any other.
    private static func reportFailure(_ store: ShortcutStore) -> @Sendable (NSRunningApplication?, Error?) -> Void {
        { _, error in
            guard let message = error?.localizedDescription else { return }
            Task { @MainActor in fail(message, store) }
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

    /// False when the terminal didn't get the command: not allowed, cancelled or another error.
    @discardableResult
    static func runInTerminal(_ command: String, store: ShortcutStore) -> Bool {
        var error: NSDictionary?
        NSAppleScript(source: TerminalApp.current.script(running: command))?.executeAndReturnError(&error)
        guard let error else { return true }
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
        return false
    }

    private static func fail(_ message: String, _ store: ShortcutStore) {
        NSSound.beep()
        store.lastError = message
    }
}
