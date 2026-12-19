import Foundation
import XCTest
@testable import Shelfie

/// The generated script ends up in people's shells, so these tests run it for real in zsh and bash.
final class ShellGeneratorTests: XCTestCase {

    // MARK: - Helpers

    /// Writes the script to a file, sources it in `shell` and runs `command`. Returns what it printed.
    private func run(_ script: String, _ command: String, shell: String = "/bin/zsh",
                     env extra: [String: String] = [:], file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let scriptFile = dir.appendingPathComponent("shelfie.sh")
        try script.write(to: scriptFile, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-c", "source \"$1\"; \(command)", "shelfie-test", scriptFile.path]
        var env = ["HOME": dir.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        env.merge(extra) { $1 }
        process.environment = env
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        process.waitUntilExit()
        let output = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errors = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(process.terminationStatus, 0, "\(shell) failed: \(errors)", file: file, line: line)
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private let shells = ["/bin/zsh", "/bin/bash"]

    // MARK: - Syntax

    func testEveryIdeaMakesAValidScript() {
        let shortcuts = Catalog.ideas.map(\.shortcut)
        let script = ShellGenerator.script(for: shortcuts)
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the ideas script")
        }
    }

    func testBigScriptDoesNotHang() {
        // Far bigger than a pipe's 64 KB buffer. The functions are joined directly instead of going
        // through script(for:), so validating 3000 shortcuts doesn't slow this test down.
        let script = (0..<3000).map {
            ShellGenerator.function(for: Shortcut(name: "cmd\($0)", kind: .command, command: "echo \"number \($0) of many\""))
        }.joined(separator: "\n\n")
        XCTAssertGreaterThan(script.utf8.count, 200_000)
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the big script")
        }
    }

    func testSyntaxErrorIsReportedWithoutTheTemporaryPath() throws {
        let tmp = FileManager.default.temporaryDirectory.path
        for shell in shells {
            let error = try XCTUnwrap(ShellGenerator.syntaxCheck("echo ok\nif then\n", shell: shell), shell)
            XCTAssertFalse(error.isEmpty, shell)
            XCTAssertFalse(error.contains(tmp), "\(shell): \(error)")
            XCTAssertFalse(error.contains("shelfie-check-"), "\(shell): \(error)")
            XCTAssertTrue(error.contains("line 2") || error.contains("line 3"), "\(shell): \(error)")
        }
    }

    /// Views check syntax while they draw. Running the main run loop meanwhile re-enters SwiftUI and stops the app.
    @MainActor
    func testSyntaxCheckDoesntRunTheMainRunLoopWhileWaiting() {
        var ranMeanwhile = false
        RunLoop.main.perform { ranMeanwhile = true }
        _ = ShellGenerator.syntaxCheck("echo \(UUID().uuidString)")
        XCTAssertFalse(ranMeanwhile)
    }

    func testMissingShellIsNotAnError() {
        XCTAssertNil(ShellGenerator.syntaxCheck("if then", shell: "/no/such/shell"))
    }

    func testEveryIdeaHasAValidUniqueName() {
        let shortcuts = Catalog.ideas.map(\.shortcut)
        for s in shortcuts {
            XCTAssertFalse(ShellGenerator.validate(s, among: shortcuts).isError, "Idea \(s.name) is invalid")
        }
        XCTAssertEqual(Set(shortcuts.map(\.name)).count, shortcuts.count, "Two ideas share a name")
    }

    func testFishScriptIsValid() throws {
        let fish = ["/opt/homebrew/bin/fish", "/usr/local/bin/fish", "/usr/bin/fish"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let fish else { throw XCTSkip("fish is not installed") }
        let script = ShellGenerator.fishScript(for: Catalog.ideas.map(\.shortcut))
        XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: fish))
    }

    func testBrokenCommandIsLeftOutAndTheRestStillLoads() throws {
        let good = Shortcut(name: "hello", kind: .command, command: "echo hello")
        let bad = Shortcut(name: "broken", kind: .command, command: "echo \"hi")
        XCTAssertTrue(ShellGenerator.validate(bad, among: [good, bad]).isError)

        let script = ShellGenerator.script(for: [good, bad])
        XCTAssertFalse(script.contains("broken()"))
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the script")
            XCTAssertEqual(try run(script, "hello", shell: shell), "hello")
        }
    }

    func testStrayBraceCantRunCodeWhenTheShellStarts() throws {
        // Inside the function this still parses, but the middle line would run on every shell start.
        let sneaky = Shortcut(name: "sneaky", kind: .command, command: "}\necho started\nother() {")
        XCTAssertTrue(ShellGenerator.validate(sneaky, among: [sneaky]).isError)

        let script = ShellGenerator.script(for: [sneaky])
        for shell in shells {
            XCTAssertEqual(try run(script, "true", shell: shell), "", "\(shell) ran code while loading")
        }
    }

    func testAHeredocWorks() throws {
        let heredoc = Shortcut(name: "greet", kind: .command, command: "cat <<EOF\nhello\nEOF")
        XCTAssertFalse(ShellGenerator.validate(heredoc, among: [heredoc]).isError)
        let script = ShellGenerator.script(for: [heredoc], forBash: true)
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the script")
            XCTAssertEqual(try run(script, "greet", shell: shell), "hello")
        }
    }

    func testAnUnfinishedHeredocIsLeftOutAndTheRestStillLoads() throws {
        // On its own this parses, but inside the function it would swallow the rest of the file.
        let good = Shortcut(name: "hello", kind: .command, command: "echo hello")
        let bad = Shortcut(name: "broken", kind: .command, command: "cat <<EOF\nhello")
        XCTAssertTrue(ShellGenerator.validate(bad, among: [bad, good]).isError)

        let script = ShellGenerator.script(for: [bad, good], forBash: true)
        XCTAssertFalse(script.contains("broken()"))
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the script")
            XCTAssertEqual(try run(script, "hello", shell: shell), "hello")
        }
    }

    func testAZshOnlyCommandIsLeftOutOnlyWhileBashIsConnected() throws {
        let good = Shortcut(name: "hello", kind: .command, command: "echo hello")
        let zshOnly = Shortcut(name: "each", kind: .command, command: "for f in a b; echo $f")
        let result = ShellGenerator.validate(zshOnly, among: [zshOnly, good])
        XCTAssertFalse(result.isError)
        XCTAssertNotNil(result.message, "the editor says it only works in zsh")

        let zshScript = ShellGenerator.script(for: [zshOnly, good])
        XCTAssertEqual(try run(zshScript, "each", shell: "/bin/zsh"), "a\nb")

        let bashScript = ShellGenerator.script(for: [zshOnly, good], forBash: true)
        XCTAssertFalse(bashScript.contains("each()"))
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(bashScript, shell: shell), "\(shell) rejects the script")
            XCTAssertEqual(try run(bashScript, "hello", shell: shell), "hello")
        }
    }

    func testATrailingBackslashCantSwallowTheClosingBrace() throws {
        let good = Shortcut(name: "hello", kind: .command, command: "echo hello")
        let bad = Shortcut(name: "slash", kind: .command, command: "echo hi \\")
        let script = ShellGenerator.script(for: [bad, good], forBash: true)
        for shell in shells {
            XCTAssertNil(ShellGenerator.syntaxCheck(script, shell: shell), "\(shell) rejects the script")
            XCTAssertEqual(try run(script, "hello", shell: shell), "hello")
        }
    }

    // MARK: - Behaviour

    func testGoToFolderHandlesSpacesQuotesAndDollarSigns() throws {
        let weird = "my \"odd\" $folder `x`"
        let folder = Shortcut(name: "jump", kind: .goToFolder, folderPath: "~/\(weird)")
        let script = ShellGenerator.script(for: [folder])
        for shell in shells {
            let out = try run(script, "mkdir -p \"$HOME/\(weird.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "$", with: "\\$").replacingOccurrences(of: "`", with: "\\`"))\" && jump && basename \"$PWD\"", shell: shell)
            XCTAssertEqual(out, weird, shell)
        }
    }

    func testCommandsGetTheirArguments() throws {
        let greet = Shortcut(name: "greet", kind: .command, command: "echo \"$1 and $2\"")
        let script = ShellGenerator.script(for: [greet])
        for shell in shells {
            XCTAssertEqual(try run(script, "greet tea biscuits", shell: shell), "tea and biscuits", shell)
        }
    }

    func testMultiLineCommands() throws {
        let two = Shortcut(name: "two", kind: .command, command: "echo one\necho two")
        let script = ShellGenerator.script(for: [two])
        XCTAssertEqual(try run(script, "two"), "one\ntwo")
    }

    func testShortcutReplacesAnAliasWithTheSameName() throws {
        let s = Shortcut(name: "hello", kind: .command, command: "echo from shelfie")
        let script = ShellGenerator.script(for: [s])
        XCTAssertEqual(try run("alias hello='echo from alias'\n" + script, "hello", shell: "/bin/zsh"), "from shelfie")
    }

    func testDisabledAndInvalidShortcutsAreLeftOut() {
        let off = Shortcut(name: "off", kind: .command, command: "echo off", isEnabled: false)
        let bad = Shortcut(name: "1bad", kind: .command, command: "echo bad")
        let ok = Shortcut(name: "ok", kind: .command, command: "echo ok")
        let script = ShellGenerator.script(for: [off, bad, ok])
        XCTAssertFalse(script.contains("off()"))
        XCTAssertFalse(script.contains("1bad()"))
        XCTAssertTrue(script.contains("ok()"))
    }

    // MARK: - Linux

    func testOnLinuxFoldersOpenWithXdgOpen() throws {
        // A fake xdg-open that writes down what it was asked to open.
        let bin = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bin) }
        let log = bin.appendingPathComponent("opened.txt")
        let fake = bin.appendingPathComponent("xdg-open")
        try "#!/bin/sh\necho \"$1\" > \"\(log.path)\"\n".write(to: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)

        let here = Shortcut(name: "here", kind: .goToFolder, folderPath: ".", folderAction: .finder)
        let script = ShellGenerator.script(for: [here])
        for shell in shells {
            try? FileManager.default.removeItem(at: log)
            // Pretend to be Linux: set OSTYPE before the script is sourced.
            _ = try run("OSTYPE=linux-gnu\n" + script, "here; sleep 0.5", shell: shell,
                        env: ["PATH": "\(bin.path):/usr/bin:/bin"])
            XCTAssertEqual(try String(contentsOf: log, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), ".", shell)
        }
    }

    func testOpenIsNeverReplaced() throws {
        let here = Shortcut(name: "here", kind: .goToFolder, folderPath: ".", folderAction: .finder)
        let script = ShellGenerator.script(for: [here])
        for shell in shells {
            // On a Mac and on Linux, "open" must stay whatever it was before.
            XCTAssertEqual(try run(script, "type open | head -1", shell: shell), "open is /usr/bin/open", shell)
            XCTAssertEqual(try run("OSTYPE=linux-gnu\n" + script, "type open | head -1", shell: shell), "open is /usr/bin/open", shell)
        }
    }

    func testOnAMacOpenInAppUsesTheRealOpen() {
        let app = Shortcut(name: "editor", kind: .openApp, appPath: "/Applications/TextEdit.app")
        let script = ShellGenerator.script(for: [app])
        XCTAssertTrue(script.contains("darwin*) command open \"$@\""))
        XCTAssertTrue(script.contains("_shelfie_open -a \"/Applications/TextEdit.app\""))
    }

    // MARK: - Validation

    func testValidation() {
        func check(_ name: String) -> ValidationResult {
            let s = Shortcut(name: name, kind: .command, command: "echo hi")
            return ShellGenerator.validate(s, among: [s])
        }
        XCTAssertTrue(check("").isError)
        XCTAssertTrue(check("has space").isError)
        XCTAssertTrue(check("9lives").isError)
        XCTAssertTrue(check("cd").isError, "shell keywords are refused")
        XCTAssertFalse(check("my-shortcut_2.0").isError)

        let a = Shortcut(name: "same", kind: .command, command: "echo a")
        let b = Shortcut(name: "same", kind: .command, command: "echo b")
        XCTAssertFalse(ShellGenerator.validate(a, among: [a, b]).isError, "the first one keeps working")
        XCTAssertTrue(ShellGenerator.validate(b, among: [a, b]).isError, "later duplicates are refused")
    }

    func testDuplicateNameKeepsTheFirstShortcutInTheScript() {
        let a = Shortcut(name: "x", kind: .command, command: "echo a")
        let b = Shortcut(name: "x", kind: .command, command: "echo b")
        XCTAssertEqual(ShellGenerator.usable([a, b]).map(\.id), [a.id])

        let script = ShellGenerator.script(for: [a, b])
        XCTAssertEqual(script.components(separatedBy: "\nx() {").count - 1, 1, "a's function appears exactly once")
        XCTAssertTrue(script.contains("\necho a\n"))
        XCTAssertFalse(script.contains("echo b"))
    }

    func testATurnedOffShortcutDoesntBlockItsName() {
        var old = Shortcut(name: "x", kind: .command, command: "echo old")
        old.isEnabled = false
        let new = Shortcut(name: "x", kind: .command, command: "echo new")
        XCTAssertFalse(ShellGenerator.validate(new, among: [old, new]).isError, "the turned off one is not in the shell")

        let script = ShellGenerator.script(for: [old, new])
        XCTAssertTrue(script.contains("\necho new\n"))
        XCTAssertFalse(script.contains("echo old"))
    }

    func testALineBreakInANoteNeverBecomesCode() throws {
        for breakText in ["\r\n", "\n", "\r", "\u{2028}", "\u{85}"] {
            let s = Shortcut(name: "dl", kind: .goToFolder, folderPath: "/tmp", note: "harmless\(breakText)echo PWNED")
            let script = ShellGenerator.function(for: s)
            for shell in shells {
                XCTAssertFalse(try run(script, "true", shell: shell).contains("PWNED"),
                               "a note with \(breakText.unicodeScalars.map { String($0.value, radix: 16) }) ran in \(shell)")
            }
        }
    }
}

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer("0.2.0", than: "0.1.0"))
        XCTAssertTrue(UpdateChecker.isNewer("v0.10.0", than: "0.9.9"))
        XCTAssertTrue(UpdateChecker.isNewer("1.0", than: "0.9.9"))
        XCTAssertFalse(UpdateChecker.isNewer("0.1.0", than: "0.1.0"))
        XCTAssertFalse(UpdateChecker.isNewer("0.1", than: "0.1.0"))
        XCTAssertFalse(UpdateChecker.isNewer("0.1.0", than: "0.2.0"))
    }

}
