import XCTest
@testable import EdithCore

final class FeatureCommandTests: XCTestCase {
    func p(_ s: String) -> Feature? { FeatureCommands.parse(s) }

    func testPosture() {
        XCTAssertEqual(p("Edith, posture coach on"), .posture(on: true))
        XCTAssertEqual(p("turn off posture reminders"), .posture(on: false))
        XCTAssertEqual(p("how's my posture today?"), .posture(on: nil))
        XCTAssertEqual(p("I'm sitting straight now"), .postureCalibrate)
    }

    func testTranslate() {
        XCTAssertEqual(p("translate where is the station to Punjabi"), .translate(text: "where is the station", to: "punjabi"))
        XCTAssertEqual(p("Translate to Hindi good morning everyone"), .translate(text: "good morning everyone", to: "hindi"))
        XCTAssertEqual(p("translate kya haal hai"), .translate(text: "kya haal hai", to: "english"))
        XCTAssertEqual(p("translator on"), .translator(on: true, to: "english"))
        XCTAssertEqual(p("stop translating"), .translator(on: false, to: "english"))
    }

    func testOthers() {
        XCTAssertEqual(p("what's my heart rate"), .heartRate)
        XCTAssertEqual(p("sound alerts on"), .soundAlerts(true))
        XCTAssertEqual(p("remember this place: blue door next to the bakery"), .placeNote("blue door next to the bakery"))
        XCTAssertEqual(p("where did I park"), .placeRecall)
        XCTAssertEqual(p("walk me to Sector 17 market"), .walkTo("sector 17 market"))
        XCTAssertEqual(p("stop navigation"), .walkStop)
        XCTAssertEqual(p("continue reading"), .readResume)
        XCTAssertEqual(p("explain that"), .readExplain)
        XCTAssertEqual(p("what's in front of me"), .look)
        XCTAssertEqual(p("laptop mouse on"), .laptopMouse(true))
        XCTAssertEqual(p("on my laptop open chrome"), .laptop("open chrome"))
    }

    func testOrdinaryTalkIsNotAFeature() {
        XCTAssertNil(p("my laptop is slow today"))
        XCTAssertEqual(p("EDITH, tell Claude Code to add a login page"),
                       .code(agent: "Claude Code", task: "add a login page"))
        XCTAssertEqual(p("ask codex to fix the failing test"), .code(agent: "Codex", task: "fix the failing test"))
        XCTAssertEqual(p("in my terminal type git status"), .code(agent: "the terminal", task: "git status"))
        XCTAssertNil(p("tell claude i said hi"))
        XCTAssertNil(p("set a reminder to call mom at 5"))
        XCTAssertNil(p("what's the weather in Delhi"))
    }

    func testOpenApps() {
        func app(_ text: String) -> String? {
            if case .openApp(let t)? = p(text) { return t.name }
            return nil
        }
        XCTAssertEqual(app("open youtube"), "YouTube")
        XCTAssertEqual(app("EDITH, open ChatGPT"), "ChatGPT")
        XCTAssertEqual(app("hey edith open the whatsapp app"), "WhatsApp")
        XCTAssertEqual(app("launch spotify please"), "Spotify")
        XCTAssertEqual(app("open claude"), "Claude")
        XCTAssertEqual(p("open the garage door"), .openUnknown("the garage door"))
        XCTAssertEqual(p("on my laptop open chrome"), .laptop("open chrome"))
    }
}
