import AppIntents
import AppKit

// Actions for Apple's Shortcuts app, Spotlight and Siri.
// They let you run your terminal shortcuts without a terminal and hand their output to other
// actions, for example Apple Intelligence.

// MARK: - Your shortcuts as something the Shortcuts app can pick from a list

struct TerminalShortcutEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Terminal Shortcut"
    static let defaultQuery = TerminalShortcutQuery()

    let id: UUID
    @Property(title: "Name") var name: String
    @Property(title: "Note") var note: String
    @Property(title: "Group") var group: String
    let symbol: String

    init(_ s: Shortcut) {
        id = s.id
        symbol = s.kind.symbol
        name = s.name
        note = s.note.isEmpty ? s.subtitle : s.note
        group = s.group
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(note)", image: .init(systemName: symbol))
    }
}

struct TerminalShortcutQuery: EntityStringQuery {
    @MainActor
    private var all: [Shortcut] { ShortcutStore.shared.shortcuts.filter { $0.isEnabled && $0.inShortcutsApp } }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [TerminalShortcutEntity] {
        all.filter { identifiers.contains($0.id) }.map(TerminalShortcutEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [TerminalShortcutEntity] {
        all.filter {
            $0.name.localizedCaseInsensitiveContains(string) || $0.note.localizedCaseInsensitiveContains(string)
        }.map(TerminalShortcutEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [TerminalShortcutEntity] {
        all.map(TerminalShortcutEntity.init)
    }
}

struct ActionError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

@MainActor
private func lookup(_ entity: TerminalShortcutEntity) throws -> Shortcut {
    let store = ShortcutStore.shared
    guard let s = store.shortcuts.first(where: { $0.id == entity.id }) else {
        throw ActionError(message: "The shortcut “\(entity.name)” doesn't exist anymore.")
    }
    guard s.isEnabled else {
        throw ActionError(message: "The shortcut “\(s.name)” is turned off in Shelfie.")
    }
    guard s.inShortcutsApp else {
        throw ActionError(message: "The shortcut “\(s.name)” isn't shown in the Shortcuts app. Turn it on in Shelfie.")
    }
    if case .error(let problem) = ShellGenerator.validate(s, among: store.shortcuts) {
        throw ActionError(message: "The shortcut “\(s.name)” has a problem: \(problem)")
    }
    return s
}

// MARK: - Run

struct RunTerminalShortcutIntent: AppIntent {
    static let title: LocalizedStringResource = "Run Terminal Shortcut"
    static let description = IntentDescription(
        "Runs one of your terminal shortcuts. Apps open, folders open in a terminal window or Finder, and commands run in a new terminal window.")
    static let openAppWhenRun = false

    @Parameter(title: "Shortcut") var shortcut: TerminalShortcutEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$shortcut)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let s = try lookup(shortcut)
        let store = ShortcutStore.shared
        store.lastError = nil
        Runner.run(s, store: store)
        if let error = store.lastError { throw ActionError(message: error) }
        return .result()
    }
}

// MARK: - Get output

struct GetShortcutOutputIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Output of Terminal Shortcut"
    static let description = IntentDescription(
        "Runs a terminal shortcut quietly in the background and gives you what it printed, ready for the next action, like asking Apple Intelligence to explain it.")
    static let openAppWhenRun = false

    @Parameter(title: "Shortcut") var shortcut: TerminalShortcutEntity
    @Parameter(title: "Arguments", description: "Words to type after the name, like 3000 for killport 3000.")
    var arguments: String?
    @Parameter(title: "In Folder", description: "The folder to run it in. Your home folder if empty.")
    var folder: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Get output of \(\.$shortcut) \(\.$arguments)") {
            \.$folder
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let s = try lookup(shortcut)
        switch s.kind {
        case .openApp:
            Runner.run(s, store: ShortcutStore.shared)
            return .result(value: "Opened \(URL(fileURLWithPath: s.appPath).deletingPathExtension().lastPathComponent)")
        case .goToFolder:
            return .result(value: (s.folderPath as NSString).expandingTildeInPath)
        case .command:
            let dir = folder?.fileURL?.path ?? FileManager.default.homeDirectoryForCurrentUser.path
            // The arguments go to the shell as separate words, never as code, so "x; rm -rf ~" stays text.
            let output = try await BackgroundShell.run(
                ShellGenerator.function(for: s) + "\n" + s.name + #" "$@""#,
                arguments: ShellWords.split(arguments ?? ""), in: dir)
            return .result(value: output)
        }
    }
}

/// Runs a script with zsh outside any terminal window and collects everything it prints.
enum BackgroundShell {
    /// More output than this stops the command: Try It and Get Output only show text.
    static let outputLimit = 1_000_000

    /// `arguments` reach the script as `$1`, `$2`, … and are never run as code.
    /// After `timeout`, or once the shell is done, everything it started is stopped too,
    /// also things it put in the background (`server &`), so nothing outlives the run.
    static func run(_ script: String, arguments: [String] = [], in folder: String,
                    timeout: TimeInterval = 120) async throws -> String {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            // A login shell, so tools from Homebrew and friends are on the PATH like in your terminal.
            process.arguments = ["-l", "-c",
                                 #"export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" TERM=dumb NO_COLOR=1"# + "\n" + script,
                                 "shelfie"] + arguments
            process.currentDirectoryURL = URL(fileURLWithPath: folder)
            process.standardInput = FileHandle.nullDevice
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            let output = Output()
            let reader = pipe.fileHandleForReading
            reader.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty { handle.readabilityHandler = nil; output.finish() } else { output.append(data) }
            }
            let exited = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in exited.signal() }
            try process.run()
            // The shell leads its own process group, so this reaches everything it started.
            let group = -process.processIdentifier

            var timedOut = false
            let deadline = Date().addingTimeInterval(timeout)
            while exited.wait(timeout: .now() + 0.1) == .timedOut {
                if output.isOverLimit { break }
                if Date() >= deadline { timedOut = true; break }
            }
            if process.isRunning {
                kill(group, SIGTERM)
                if exited.wait(timeout: .now() + 1) == .timedOut { kill(group, SIGKILL); exited.wait() }
            }
            // Give the last output a moment, then stop what the shell left running in the background.
            output.waitForEnd(seconds: 0.3)
            kill(group, SIGKILL)
            reader.readabilityHandler = nil
            // Take what is still waiting in the pipe, without waiting for more.
            let fd = reader.fileDescriptor
            _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while !output.isOverLimit {
                let count = read(fd, &buffer, buffer.count)
                guard count > 0 else { break }
                output.append(Data(buffer[0..<count]))
            }

            let text = output.text
                .replacingOccurrences(of: #"\u{1B}\[[0-9;]*[A-Za-z]"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if timedOut {
                throw ActionError(message: "Stopped after \(Int(timeout)) seconds.\n\(text)")
            }
            if output.isOverLimit {
                throw ActionError(message: "Stopped: it printed more than \(outputLimit / 1_000_000) MB.\n\(text.prefix(2_000))")
            }
            if process.terminationReason == .uncaughtSignal {
                throw ActionError(message: "Stopped by signal \(process.terminationStatus).\n\(text)")
            }
            return text
        }.value
    }

    /// Output collected from another thread, up to the limit.
    private final class Output: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        private var over = false
        private let ended = DispatchSemaphore(value: 0)

        func append(_ chunk: Data) {
            lock.lock(); defer { lock.unlock() }
            guard !over else { return }
            data.append(chunk.prefix(BackgroundShell.outputLimit + 1 - data.count))
            if data.count > BackgroundShell.outputLimit { over = true }
        }

        func finish() { ended.signal() }
        func waitForEnd(seconds: Double) { _ = ended.wait(timeout: .now() + seconds) }

        var isOverLimit: Bool { lock.lock(); defer { lock.unlock() }; return over }
        var text: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
    }
}

/// Splits typed arguments into words like a shell does for quotes, without running or expanding anything.
/// `a "b c" 'd e' f\ g` becomes ["a", "b c", "d e", "f g"]. `$HOME`, `*` and `;` stay plain text.
enum ShellWords {
    static func split(_ text: String) -> [String] {
        var words: [String] = []
        var word = ""
        var inWord = false
        var quote: Character?
        var escaped = false
        for c in text {
            if escaped {
                word.append(c); escaped = false; inWord = true
            } else if let q = quote {
                if c == q { quote = nil }
                else if c == "\\" && q == "\"" { escaped = true }
                else { word.append(c) }
            } else if c == "'" || c == "\"" {
                quote = c; inWord = true
            } else if c == "\\" {
                escaped = true
            } else if c.isWhitespace {
                if inWord { words.append(word); word = ""; inWord = false }
            } else {
                word.append(c); inWord = true
            }
        }
        if inWord || escaped { words.append(word) }
        return words
    }
}

// MARK: - Ready made phrases for Spotlight and Siri

struct ShelfiePhrases: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RunTerminalShortcutIntent(),
            phrases: [
                "Run \(\.$shortcut) in \(.applicationName)",
                "Run a shortcut in \(.applicationName)",
            ],
            shortTitle: "Run Shortcut",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: GetShortcutOutputIntent(),
            phrases: [
                "Get the output of \(\.$shortcut) in \(.applicationName)",
                "Get shortcut output from \(.applicationName)",
            ],
            shortTitle: "Get Output",
            systemImageName: "text.alignleft"
        )
    }
}
