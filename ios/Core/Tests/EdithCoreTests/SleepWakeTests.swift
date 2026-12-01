import XCTest
@testable import EdithCore

final class SleepWakeTests: XCTestCase {
    func testSleepPhrases() {
        XCTAssertTrue(SleepWake.isSleep("Okay, that's enough, you can go off."))
        XCTAssertTrue(SleepWake.isSleep("Go to sleep"))
        XCTAssertTrue(SleepWake.isSleep("Goodnight EDITH"))
        XCTAssertTrue(SleepWake.isSleep("EDITH shut down"))
        XCTAssertTrue(SleepWake.isSleep("that's enough for now, you can rest"))
        XCTAssertTrue(SleepWake.isSleep("Jarvis, power down"))
    }

    func testOrdinaryTalkDoesNotSleep() {
        XCTAssertFalse(SleepWake.isSleep("turn off the lights"))
        XCTAssertFalse(SleepWake.isSleep("that's enough sugar"))
        XCTAssertFalse(SleepWake.isSleep("the alarm will go off at six"))
        XCTAssertFalse(SleepWake.isSleep("we should shut down the old server and migrate everything to the new cluster soon"))
    }

    func testWake() {
        XCTAssertTrue(SleepWake.isWake("EDITH, wake up"))
        XCTAssertTrue(SleepWake.isWake("wake up"))
        XCTAssertTrue(SleepWake.isWake("Jarvis"))
        XCTAssertTrue(SleepWake.isWake("are you there?"))
        XCTAssertTrue(SleepWake.isWake("Friday, you up", names: ["friday"]))
        XCTAssertFalse(SleepWake.isWake("let's grab lunch after the meeting"))
    }
}
