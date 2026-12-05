import XCTest
@testable import EdithCore

final class TerminalRiskTests: XCTestCase {
    func testPlainEditsAreNotRisky() {
        XCTAssertFalse(TerminalRisk.isRisky("add a login page"))
        XCTAssertFalse(TerminalRisk.isRisky("fix the failing test"))
        XCTAssertFalse(TerminalRisk.isRisky("move the header into its own component"))
        XCTAssertFalse(TerminalRisk.isRisky("git status"))
    }

    func testDeletingInstallingAndNetworkAreRisky() {
        XCTAssertTrue(TerminalRisk.isRisky("remove the old auth module"))
        XCTAssertTrue(TerminalRisk.isRisky("install tailwind"))
        XCTAssertTrue(TerminalRisk.isRisky("git push to main"))
        XCTAssertTrue(TerminalRisk.isRisky("deploy the site"))
        XCTAssertTrue(TerminalRisk.isRisky("rm -rf build"))
        XCTAssertTrue(TerminalRisk.isRisky("overwrite the config with defaults"))
    }

    func testMoveIsNotMistakenForRemove() {
        XCTAssertFalse(TerminalRisk.isRisky("move utils to lib"))
        XCTAssertTrue(TerminalRisk.isRisky("remove utils from lib"))
    }
}
