import XCTest
@testable import BatteryAlertCore

final class BubbleBrainTests: XCTestCase {
    let copy: [BubblePool: [String]] = [
        .polite: ["p1", "p2"], .needy: ["n1", "n2"], .dramatic: ["d1", "d2"],
        .shake: ["s1", "s2"], .full: ["f1", "f2"], .bye: ["b1", "b2"],
    ]

    /// Always picks the first candidate, so repeats are only avoided by filtering.
    private func brain() -> BubbleBrain { BubbleBrain(copy: copy, random: { _ in 0 }) }

    func testPoolByThreshold() {
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 20).0, .polite)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 11).0, .polite)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 10).0, .needy)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 4).0, .needy)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 3).0, .dramatic)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 3).1, .red)
        XCTAssertEqual(BubbleBrain.pool(forThreshold: 4).1, .amber)
    }

    func testArrivalLines() {
        var b = brain()
        XCTAssertEqual(b.arrive(threshold: 20, level: 20), BubbleLine(text: "p1", tone: .amber))
        XCTAssertEqual(b.arrive(threshold: 3, level: 3), BubbleLine(text: "d1", tone: .red))
        XCTAssertEqual(b.arrive(threshold: nil, level: 80), BubbleLine(text: "f1", tone: .amber))
    }

    func testNeverSameLineTwiceInARow() {
        var b = brain()
        XCTAssertEqual(b.arrive(threshold: 20, level: 20).text, "p1")
        XCTAssertEqual(b.arrive(threshold: 20, level: 20).text, "p2")
        XCTAssertEqual(b.arrive(threshold: 20, level: 20).text, "p1")
    }

    func testShakeLineAtMostEvery3Percent() {
        var b = brain()
        _ = b.arrive(threshold: 20, level: 20)
        XCTAssertNil(b.drop(level: 19, newThreshold: nil))
        XCTAssertNil(b.drop(level: 18, newThreshold: nil))
        XCTAssertEqual(b.drop(level: 17, newThreshold: nil), BubbleLine(text: "s1", tone: .amber))
        XCTAssertNil(b.drop(level: 16, newThreshold: nil))
        XCTAssertNil(b.drop(level: 15, newThreshold: nil))
        XCTAssertEqual(b.drop(level: 14, newThreshold: nil)?.text, "s2")
    }

    func testShakeKeepsCurrentTone() {
        var b = brain()
        _ = b.arrive(threshold: 3, level: 3)
        XCTAssertEqual(b.drop(level: 0, newThreshold: nil)?.tone, .red)
    }

    func testNewThresholdWhilePerchedSwitchesPool() {
        var b = brain()
        _ = b.arrive(threshold: 20, level: 11)
        XCTAssertEqual(b.drop(level: 10, newThreshold: 10), BubbleLine(text: "n1", tone: .amber))
        XCTAssertEqual(b.drop(level: 3, newThreshold: 3), BubbleLine(text: "d1", tone: .red))
    }

    func testByeKeepsTone() {
        var b = brain()
        _ = b.arrive(threshold: 3, level: 2)
        XCTAssertEqual(b.bye(), BubbleLine(text: "b1", tone: .red))
    }

    func testSingleLinePoolCanRepeat() {
        var b = BubbleBrain(copy: [.bye: ["only"]], random: { _ in 0 })
        XCTAssertEqual(b.bye().text, "only")
        XCTAssertEqual(b.bye().text, "only")
    }

    func testLoadCopyJSON() throws {
        let json = #"{"polite": ["Psst.\nCable?"], "bye": ["Nom. Bye!"], "extra": ["x"]}"#
        let copy = try BubbleBrain.loadCopy(from: Data(json.utf8))
        XCTAssertEqual(copy[.polite], ["Psst.\nCable?"])
        XCTAssertEqual(copy[.bye], ["Nom. Bye!"])
        XCTAssertEqual(copy.count, 2)
    }
}
