import XCTest
@testable import Shelfie

@MainActor
final class GroupColorTests: XCTestCase {
    func testAutomaticColorIsStableAndNeverGray() {
        for name in ["Development", "Git", "Apps", "Network", "x"] {
            XCTAssertEqual(GroupColor.automatic(for: name), GroupColor.automatic(for: name))
            XCTAssertNotEqual(GroupColor.automatic(for: name), .gray)
        }
    }

    func testPickedColorWinsAndFollowsARename() {
        let store = ShortcutStore(inMemory: [Shortcut(name: "gs", kind: .command, command: "git status", group: "Git")])
        store.setColor(.teal, ofGroup: "Git")
        XCTAssertEqual(store.color(ofGroup: "Git"), .teal)
        store.renameGroup("Git", to: "Source")
        XCTAssertEqual(store.color(ofGroup: "Source"), .teal)
        XCTAssertNil(store.groupColors["Git"])
    }

    func testNoGroupHasNoColorToPick() {
        let store = ShortcutStore(inMemory: [])
        store.setColor(.red, ofGroup: "")
        XCTAssertTrue(store.groupColors.isEmpty)
    }

    func testArgumentsAreReadFromTheCommand() {
        func args(_ command: String) -> [String] {
            ShortcutEditor.arguments(of: Shortcut(name: "x", kind: .command, command: command))
        }
        XCTAssertEqual(args("git status"), [])
        XCTAssertEqual(args(#"lsof -ti tcp:"$1""#), ["first"])
        XCTAssertEqual(args(#"python3 -m http.server "${1:-8000}""#), ["[first]"])
        XCTAssertEqual(args(#"cp "$1" "$2""#), ["first", "second"])
        XCTAssertEqual(args(#"printf '%s' "$2""#), ["first", "second"], "the second word needs a first one")
        XCTAssertEqual(args(#"npm run "$@""#), ["words…"])
        XCTAssertEqual(ShortcutEditor.arguments(of: Shortcut(name: "p", kind: .goToFolder, folderPath: "~")), [])
    }

    func testAGroupYouMakeStaysWhileEmpty() {
        let store = ShortcutStore(inMemory: [Shortcut(name: "gs", kind: .command, command: "git status", group: "Git")])
        XCTAssertEqual(store.createGroup(" Work ", color: .green), "Work")
        XCTAssertEqual(store.groups, ["Work", "Git"])
        XCTAssertEqual(store.color(ofGroup: "Work"), .green)
        XCTAssertNil(store.createGroup("work", color: .red), "names are unique, ignoring case")
        XCTAssertNotNil(store.groupNameProblem(""))
    }

    func testDeletingAGroupKeepsItsShortcuts() {
        let store = ShortcutStore(inMemory: [Shortcut(name: "gs", kind: .command, command: "git status", group: "Git")])
        store.createGroup("Git", color: .orange)
        store.groupFilter = "Git"
        store.deleteGroup("Git")
        XCTAssertEqual(store.shortcuts.map(\.group), [""])
        XCTAssertTrue(store.groups.isEmpty)
        XCTAssertNil(store.groupFilter)
        XCTAssertNil(store.groupColors["Git"])
    }

    func testRenamingASavedGroupKeepsItsPlace() {
        let store = ShortcutStore(inMemory: [])
        store.createGroup("A", color: .blue)
        store.createGroup("B", color: .red)
        store.renameGroup("A", to: "Work")
        XCTAssertEqual(store.groups, ["Work", "B"])
        XCTAssertEqual(store.color(ofGroup: "Work"), .blue)
        XCTAssertNil(store.groupNameProblem("Work", renaming: "Work"), "keeping its own name is fine")
    }

    func testHexColorsAreReadAndSaved() {
        XCTAssertEqual(GroupColor(saved: "ff8800")?.rawValue, "#FF8800")
        XCTAssertEqual(GroupColor(saved: "#1a2B3c")?.rawValue, "#1A2B3C")
        XCTAssertEqual(GroupColor(saved: "teal"), .teal)
        XCTAssertNil(GroupColor(saved: "#12345"))
        XCTAssertNil(GroupColor(saved: "#GGGGGG"))
        XCTAssertNil(GroupColor(saved: "pink"))
        XCTAssertEqual(GroupColor(saved: "#FF8800")?.hex, "#FF8800")
        XCTAssertTrue(GroupColor(saved: "#FF8800")!.isCustom)
        XCTAssertFalse(GroupColor.blue.isCustom)
    }

    func testAHexColorSurvivesSavingAndLoading() {
        let defaults = UserDefaults(suiteName: "shelfie-test-\(UUID().uuidString)")!
        GroupColors.save(["Work": GroupColor(saved: "#FF8800")!, "Git": .orange], defaults)
        let loaded = GroupColors.load(defaults)
        XCTAssertEqual(loaded["Work"]?.rawValue, "#FF8800")
        XCTAssertEqual(loaded["Git"], .orange)
    }

    func testAGroupCanBeRenamedByCaseOnly() {
        let store = ShortcutStore(inMemory: [Shortcut(name: "a", kind: .command, command: "true", group: "work")])
        XCTAssertNil(store.groupNameProblem("Work", renaming: "work"))
        XCTAssertNotNil(store.groupNameProblem("Work"))
    }

    func testShowingAShortcutLeavesAGroupItIsntIn() {
        let other = Shortcut(name: "b", kind: .command, command: "true", group: "Home")
        let store = ShortcutStore(inMemory: [Shortcut(name: "a", kind: .command, command: "true", group: "Work"), other])
        store.groupFilter = "Work"
        store.reveal(other)
        XCTAssertNil(store.groupFilter)
        XCTAssertEqual(store.selection, other.id)
    }
}
