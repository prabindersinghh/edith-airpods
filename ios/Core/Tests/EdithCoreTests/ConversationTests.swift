import XCTest
@testable import EdithCore

final class ConversationTests: XCTestCase {
    func testChunkerSplitsStreamedSentences() {
        var c = SentenceChunker(minimumLength: 10)
        var out: [String] = []
        for piece in ["Good eve", "ning, Prabinder. Your ", "next meeting is at six! ", "Shall I brief you?"] {
            out += c.feed(piece)
        }
        XCTAssertEqual(out, ["Good evening, Prabinder.", "Your next meeting is at six!"])
        XCTAssertEqual(c.flush(), "Shall I brief you?")
        XCTAssertNil(c.flush())
    }

    func testChunkerHoldsShortPieces() {
        var c = SentenceChunker(minimumLength: 20)
        XCTAssertEqual(c.feed("Yes. That works for me. "), ["Yes. That works for me."])
    }

    func testChunkerSkipsAbbreviations() {
        var c = SentenceChunker(minimumLength: 5)
        XCTAssertEqual(c.feed("Ask Dr. Rao about it. Then call. "), ["Ask Dr. Rao about it.", "Then call."])
    }

    func testDismissal() {
        XCTAssertTrue(Dismissal.isDismissal("Thanks!"))
        XCTAssertTrue(Dismissal.isDismissal("okay that's all"))
        XCTAssertTrue(Dismissal.isDismissal("Theek hai, shukriya"))
        XCTAssertFalse(Dismissal.isDismissal("thanks, and what about tomorrow's schedule then"))
        XCTAssertFalse(Dismissal.isDismissal("What time is it"))
    }

    func testJarvisAndCustomWakeNames() {
        XCTAssertEqual(VoiceCommands.parse("Jarvis, what's the weather like"), .ask("what's the weather like"))
        XCTAssertEqual(VoiceCommands.parse("Friday how far is Delhi", extraWakeNames: ["friday"]),
                       .ask("how far is delhi"))
        XCTAssertNil(VoiceCommands.parse("Friday is a holiday"))
    }
}
