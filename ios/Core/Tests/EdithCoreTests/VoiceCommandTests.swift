import XCTest
@testable import EdithCore

final class VoiceCommandTests: XCTestCase {
    func testConnectClaude() {
        XCTAssertEqual(VoiceCommands.parse("Connect me to Claude"), .connect(.claude))
        XCTAssertEqual(VoiceCommands.parse("connect me to cloud"), .connect(.claude))
        XCTAssertEqual(VoiceCommands.parse("Okay talk to Clawed please"), .connect(.claude))
    }

    func testConnectChatGPT() {
        XCTAssertEqual(VoiceCommands.parse("Connect me to ChatGPT"), .connect(.chatgpt))
        XCTAssertEqual(VoiceCommands.parse("connect me to chat GPT"), .connect(.chatgpt))
        XCTAssertEqual(VoiceCommands.parse("connect me to chat g p t"), .connect(.chatgpt))
        XCTAssertEqual(VoiceCommands.parse("switch to chat gbt"), .connect(.chatgpt))
        XCTAssertEqual(VoiceCommands.parse("connect me to llama"), .connect(.llama))
        XCTAssertEqual(VoiceCommands.parse("talk to meta"), .connect(.llama))
    }

    func testDisconnect() {
        XCTAssertEqual(VoiceCommands.parse("Disconnect."), .disconnect)
        XCTAssertEqual(VoiceCommands.parse("okay hang up"), .disconnect)
        XCTAssertEqual(VoiceCommands.parse("end the call"), .disconnect)
        // Inside a longer sentence it is talk, not a command.
        XCTAssertNil(VoiceCommands.parse("and then he told me to hang up the phone because the meeting ran long"))
    }

    func testWakeWord() {
        XCTAssertEqual(VoiceCommands.parse("Hey EDITH what is the capital of Peru"),
                       .ask("what is the capital of peru"))
        XCTAssertEqual(VoiceCommands.parse("Edith, remind me what we decided"),
                       .ask("remind me what we decided"))
    }

    func testOrdinaryTalkIsNotACommand() {
        XCTAssertNil(VoiceCommands.parse("The data is stored in the cloud"))
        XCTAssertNil(VoiceCommands.parse("I edited the document yesterday"))
        XCTAssertNil(VoiceCommands.parse(""))
    }
}
