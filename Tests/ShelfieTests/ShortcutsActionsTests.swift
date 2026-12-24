import Foundation
import XCTest
@testable import Shelfie

/// Arguments for "Get Output" can come from the clipboard, the web or an AI, so they must never run as code.
final class ShortcutsActionsTests: XCTestCase {

    func testSplitsWordsLikeAShell() {
        XCTAssertEqual(ShellWords.split("3000"), ["3000"])
        XCTAssertEqual(ShellWords.split("  a   b  "), ["a", "b"])
        XCTAssertEqual(ShellWords.split(#"a "b c" 'd e' f\ g"#), ["a", "b c", "d e", "f g"])
        XCTAssertEqual(ShellWords.split(#""say \"hi\"""#), [#"say "hi""#])
        XCTAssertEqual(ShellWords.split(#"'' """#), ["", ""])
        XCTAssertEqual(ShellWords.split(""), [])
    }

    func testKeepsShellCharactersAsText() {
        XCTAssertEqual(ShellWords.split("x; rm -rf ~"), ["x;", "rm", "-rf", "~"])
        XCTAssertEqual(ShellWords.split("$HOME *.txt $(whoami) `id`"), ["$HOME", "*.txt", "$(whoami)", "`id`"])
    }

    func testArgumentsReachTheShortcutAsTextNotCode() async throws {
        let s = Shortcut(name: "show", kind: .command, command: #"printf '%s\n' "$@""#)
        let output = try await BackgroundShell.run(
            ShellGenerator.function(for: s) + "\n" + s.name + #" "$@""#,
            arguments: ShellWords.split(#""x; echo injected" $HOME $(whoami)"#),
            in: FileManager.default.temporaryDirectory.path)
        XCTAssertEqual(output, "x; echo injected\n$HOME\n$(whoami)")
    }

    /// Something put in the background can't keep the run going past its limit, or outlive it.
    func testTheTimeLimitAlsoStopsBackgroundedCommands() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("shelfie-bg-\(UUID().uuidString)")
        let start = Date()
        do {
            _ = try await BackgroundShell.run("(sleep 3; touch '\(marker.path)') & sleep 30",
                                              in: FileManager.default.temporaryDirectory.path, timeout: 1)
            XCTFail("should have stopped")
        } catch let error as ActionError {
            XCTAssertTrue(error.message.hasPrefix("Stopped after 1 seconds"))
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
        try await Task.sleep(for: .seconds(3))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path), "the background job outlived the run")
    }

    func testABackgroundJobDoesntKeepAFinishedRunWaiting() async throws {
        let start = Date()
        let output = try await BackgroundShell.run("sleep 20 & echo done",
                                                   in: FileManager.default.temporaryDirectory.path, timeout: 10)
        XCTAssertEqual(output, "done")
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testEndlessOutputIsCutOff() async throws {
        do {
            _ = try await BackgroundShell.run("yes", in: FileManager.default.temporaryDirectory.path, timeout: 20)
            XCTFail("should have stopped")
        } catch let error as ActionError {
            XCTAssertTrue(error.message.hasPrefix("Stopped: it printed more than"))
        }
    }

    func testAShellThatGetsKilledIsAnError() async throws {
        do {
            _ = try await BackgroundShell.run("echo before; kill -KILL $$", in: FileManager.default.temporaryDirectory.path)
            XCTFail("should have thrown")
        } catch let error as ActionError {
            XCTAssertEqual(error.message, "Stopped by signal 9.\nbefore")
        }
    }
}
