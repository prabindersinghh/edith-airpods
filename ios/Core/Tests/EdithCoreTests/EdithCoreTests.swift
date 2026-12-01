import XCTest
@testable import EdithCore

final class GestureTests: XCTestCase {
    let rate = 50.0
    let rad = Double.pi / 180

    /// Runs a synthetic head trace (degrees, as functions of time) through a detector.
    func run(seconds: Double, roll: (Double) -> Double = { _ in 0 },
             pitch: (Double) -> Double = { _ in 0 }, yaw: (Double) -> Double = { _ in 0 },
             config: GestureConfig = GestureConfig()) -> [HeadGesture] {
        let detector = GestureDetector(config: config)
        var out: [HeadGesture] = []
        var t = 0.0
        while t < seconds {
            if let g = detector.process(t: t, roll: roll(t) * rad, pitch: pitch(t) * rad, yaw: yaw(t) * rad) {
                out.append(g)
            }
            t += 1 / rate
        }
        return out
    }

    /// A smooth bump from 0 up to `height` and back over `width` seconds, starting at `start`.
    func bump(_ t: Double, start: Double, width: Double, height: Double) -> Double {
        guard t >= start, t <= start + width else { return 0 }
        return height * sin(.pi * (t - start) / width)
    }

    func testStillHeadFiresNothing() {
        XCTAssertEqual(run(seconds: 10), [])
    }

    func testSlowDriftFiresNothing() {
        // Slowly turning and tilting over ten seconds is posture, not a gesture.
        let out = run(seconds: 10, roll: { $0 * 1.5 }, pitch: { $0 * -1.2 }, yaw: { $0 * 6 })
        XCTAssertEqual(out, [])
    }

    func testTiltRightAndHold() {
        let out = run(seconds: 4, roll: { t in t > 1 && t < 2.5 ? 30 : 0 })
        XCTAssertEqual(out, [.tiltRight])
    }

    func testTiltLeftAndHold() {
        let out = run(seconds: 4, roll: { t in t > 1 && t < 2.5 ? -30 : 0 })
        XCTAssertEqual(out, [.tiltLeft])
    }

    func testSwapTilt() {
        var config = GestureConfig()
        config.swapTilt = true
        let out = run(seconds: 4, roll: { t in t > 1 && t < 2.5 ? 30 : 0 }, config: config)
        XCTAssertEqual(out, [.tiltLeft])
    }

    func testBriefTiltDoesNotFire() {
        let out = run(seconds: 4, roll: { t in t > 1 && t < 1.2 ? 30 : 0 })
        XCTAssertEqual(out, [])
    }

    func testDoubleNod() {
        let out = run(seconds: 4, pitch: { t in
            self.bump(t, start: 1.0, width: 0.35, height: -20) + self.bump(t, start: 1.5, width: 0.35, height: -20)
        })
        XCTAssertEqual(out, [.doubleNod])
    }

    func testSingleNodDoesNotFire() {
        let out = run(seconds: 4, pitch: { t in self.bump(t, start: 1.0, width: 0.35, height: -20) })
        XCTAssertEqual(out, [])
    }

    func testSlowLookDownIsNotANod() {
        let out = run(seconds: 6, pitch: { t in t > 1 && t < 3 ? -30 : 0 })
        XCTAssertEqual(out, [])
    }

    func testShake() {
        let out = run(seconds: 4, yaw: { t in
            guard t > 1, t < 1.9 else { return 0 }
            return 25 * sin(2 * .pi * (t - 1) / 0.6)
        })
        XCTAssertEqual(out, [.shake])
    }

    func testLookingAroundOnceIsNotAShake() {
        // Turn to the right, hold, come back.
        let out = run(seconds: 6, yaw: { t in t > 1 && t < 3 ? 40 : 0 })
        XCTAssertEqual(out, [])
    }

    func testWrap() {
        XCTAssertEqual(GestureDetector.wrap(3 * .pi / 2), -.pi / 2, accuracy: 1e-9)
        XCTAssertEqual(GestureDetector.wrap(-3 * .pi / 2), .pi / 2, accuracy: 1e-9)
    }
}

final class SpeechTests: XCTestCase {
    func testFillerCount() {
        let counter = FillerCounter()
        XCTAssertEqual(counter.count(in: "So basically, you know, I mean it works. Basically!"), 4)
        XCTAssertEqual(counter.count(in: "A clean sentence with no fillers."), 0)
    }

    func testCustomFillers() {
        let counter = FillerCounter(list: "like, right")
        XCTAssertEqual(counter.count(in: "It was like, right, like that"), 3)
    }

    func testPaceIgnoresRevisions() {
        var meter = PaceMeter(window: 20)
        // 30 words arrive over 10 seconds, with the recogniser briefly revising down.
        meter.observe(wordCount: 10, at: 1)
        meter.observe(wordCount: 8, at: 2)
        meter.observe(wordCount: 20, at: 5)
        meter.observe(wordCount: 30, at: 11)
        let wpm = meter.wordsPerMinute(at: 11)!
        // 10 + 12 + 10 = 32 words counted over 10 s.
        XCTAssertEqual(wpm, 192, accuracy: 1)
    }

    func testPaceNeedsEnoughSpeech() {
        var meter = PaceMeter()
        meter.observe(wordCount: 3, at: 1)
        XCTAssertNil(meter.wordsPerMinute(at: 2))
    }

    func testQuestionCue() {
        XCTAssertTrue(Cue.isQuestion("So what is your pricing for a year"))
        XCTAssertTrue(Cue.isQuestion("Okay. Can you send it by Friday"))
        XCTAssertTrue(Cue.isQuestion("That is fine?"))
        XCTAssertTrue(Cue.isQuestion("Theek hai. Kitna time lagega"))
        XCTAssertFalse(Cue.isQuestion("I will send it tomorrow."))
    }
}

final class RecallTests: XCTestCase {
    func entries() -> [RecallEntry] {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        return [
            "Good morning everyone",
            "The price for the annual plan is forty thousand",
            "We can discount it to thirty five",
            "Lunch at one",
            "Deadline for the proposal is Friday",
        ].enumerated().map { RecallEntry(t: base.addingTimeInterval(Double($0.offset) * 60), kind: .heard, text: $0.element) }
    }

    func testFind() {
        let hits = RecallSearch.find("price annual", in: entries())
        XCTAssertEqual(hits.count, 1)
        XCTAssertTrue(hits[0].text.contains("forty"))
    }

    func testContextIncludesNeighbours() {
        let ctx = RecallSearch.context(for: "What did they say about the price?", in: entries(), neighbours: 1)
        let texts = ctx.map { $0.text }
        XCTAssertTrue(texts.contains { $0.contains("forty") })
        XCTAssertTrue(texts.contains { $0.contains("thirty five") })
        XCTAssertFalse(texts.contains { $0.contains("Friday") })
        // Time order is kept.
        XCTAssertEqual(ctx, ctx.sorted { $0.t < $1.t })
    }

    func testEntryRoundTrip() throws {
        let e = RecallEntry(t: Date(timeIntervalSince1970: 1_800_000_000), kind: .bookmark, text: "hi")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let back = try decoder.decode(RecallEntry.self, from: encoder.encode(e))
        XCTAssertEqual(back, e)
    }
}

final class TextTests: XCTestCase {
    func testStripHTML() {
        let html = "<html><head><style>p{}</style><script>var x=1</script></head><body><h1>Title</h1><p>Hello &amp; welcome</p></body></html>"
        let text = TextTools.stripHTML(html)
        XCTAssertEqual(text, "Title\nHello & welcome")
    }

    func testSections() {
        let s = TextTools.sections("Overview here.\n###\n**Part one** text\n###\n\n###\nPart two")
        XCTAssertEqual(s, ["Overview here.", "Part one text", "Part two"])
    }

    func testRSS() {
        let xml = """
        <?xml version="1.0"?><rss version="2.0"><channel><title>Feed</title>
        <item><title>First</title><link>https://a.example/1</link><description><![CDATA[<p>Body one</p>]]></description></item>
        <item><title>Second</title><link>https://a.example/2</link><description>Body two</description></item>
        </channel></rss>
        """
        XCTAssertTrue(FeedParser.looksLikeFeed(xml))
        let items = FeedParser.parse(xml.data(using: .utf8)!)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].title, "First")
        XCTAssertEqual(items[0].summary, "Body one")
        XCTAssertEqual(items[1].link, "https://a.example/2")
    }

    func testAtom() {
        let xml = """
        <feed xmlns="http://www.w3.org/2005/Atom"><title>F</title>
        <entry><title>Post</title><link href="https://b.example/p"/><summary>Short</summary></entry></feed>
        """
        let items = FeedParser.parse(xml.data(using: .utf8)!)
        XCTAssertEqual(items, [FeedItem(title: "Post", link: "https://b.example/p", summary: "Short")])
    }
}
