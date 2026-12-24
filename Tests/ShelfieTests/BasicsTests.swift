import XCTest
@testable import Shelfie

final class BasicsTests: XCTestCase {
    func testRiskyExamplesAreTheOnesThatDeleteOrForce() {
        func risky(_ code: String) -> Bool { Catalog.Example(code: code, meaning: "").isRisky }
        XCTAssertFalse(risky("rm file.txt"))
        XCTAssertFalse(risky("rm -i *.log"))
        XCTAssertTrue(risky("rm -r folder"))
        XCTAssertTrue(risky("rm -rf build"))
        XCTAssertTrue(risky("sudo rm -rf /tmp/x"))
        XCTAssertFalse(risky("kill 1234"))
        XCTAssertTrue(risky("kill -9 1234"))
        XCTAssertFalse(risky("diskutil list"))
        XCTAssertTrue(risky("diskutil eraseDisk APFS Empty disk4"))
        XCTAssertFalse(risky("grep -rf patterns.txt ."), "only commands that can destroy things")
    }

    func testEveryCautionBelongsToARealCommand() {
        let titles = Set(Catalog.basics.map(\.title))
        for name in Catalog.cautions.keys {
            XCTAssertTrue(titles.contains(name), "\(name) has a caution but no entry")
        }
        XCTAssertEqual(Catalog.basics.first { $0.title == "rm" }?.caution?.level, .careful)
        XCTAssertNil(Catalog.basics.first { $0.title == "ls" }?.caution)
    }
}
