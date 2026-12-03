import XCTest
@testable import BatteryAlertCore

final class BatDirectorTests: XCTestCase {
    let settings = BatSettings(thresholds: [20, 10, 3], unplugAt: 80, shooDuration: 600)
    let t0 = Date(timeIntervalSince1970: 0)

    private func battery(_ level: Int) -> BatteryReading { .init(level: level, isOnBattery: true) }
    private func charging(_ level: Int) -> BatteryReading { .init(level: level, isOnBattery: false) }

    func testUnpluggedAboveThresholdsNeverSummons() {
        var d = BatDirector()
        XCTAssertEqual(d.process(battery(79), settings: settings, now: t0), [])
        XCTAssertEqual(d.process(battery(21), settings: settings, now: t0), [])
    }

    func testArrivesAtThresholdThenShakesPerDrop() {
        var d = BatDirector()
        XCTAssertEqual(d.process(battery(21), settings: settings, now: t0), [])
        XCTAssertEqual(d.process(battery(20), settings: settings, now: t0), [.arrive])
        XCTAssertEqual(d.process(battery(20), settings: settings, now: t0), [])
        XCTAssertEqual(d.process(battery(19), settings: settings, now: t0), [.shake])
        // New threshold while present: shake, not a second arrival.
        XCTAssertEqual(d.process(battery(10), settings: settings, now: t0), [.shake])
    }

    func testSleepCrossingSeveralArrivesOnce() {
        var d = BatDirector()
        _ = d.process(battery(50), settings: settings, now: t0)
        XCTAssertEqual(d.process(battery(2), settings: settings, now: t0), [.arrive])
        XCTAssertEqual(d.process(battery(2), settings: settings, now: t0), [])
    }

    func testPlugInDepartsAndResets() {
        var d = BatDirector()
        _ = d.process(battery(15), settings: settings, now: t0)
        XCTAssertEqual(d.process(charging(15), settings: settings, now: t0), [.depart])
        XCTAssertTrue(d.engine.fired.isEmpty)
        XCTAssertEqual(d.process(battery(15), settings: settings, now: t0), [.arrive])
    }

    func testShooReturnsAfterDuration() {
        var d = BatDirector()
        _ = d.process(battery(15), settings: settings, now: t0)
        XCTAssertEqual(d.shoo(settings: settings, now: t0), [.depart])
        XCTAssertEqual(d.nextWake, t0.addingTimeInterval(600))
        XCTAssertEqual(d.process(battery(14), settings: settings, now: t0.addingTimeInterval(300)), [])
        XCTAssertEqual(d.process(battery(14), settings: settings, now: t0.addingTimeInterval(600)), [.arrive])
        XCTAssertNil(d.nextWake)
    }

    func testNewThresholdOverridesShoo() {
        var d = BatDirector()
        _ = d.process(battery(15), settings: settings, now: t0)
        _ = d.shoo(settings: settings, now: t0)
        XCTAssertEqual(d.process(battery(10), settings: settings, now: t0.addingTimeInterval(60)), [.arrive])
    }

    func testShooThenPlugInCancelsReturn() {
        var d = BatDirector()
        _ = d.process(battery(15), settings: settings, now: t0)
        _ = d.shoo(settings: settings, now: t0)
        XCTAssertEqual(d.process(charging(15), settings: settings, now: t0), [])
        XCTAssertNil(d.nextWake)
    }

    func testShooWhenAwayDoesNothing() {
        var d = BatDirector()
        XCTAssertEqual(d.shoo(settings: settings, now: t0), [])
    }

    func testUnplugNudgeOncePerCharge() {
        var d = BatDirector()
        XCTAssertEqual(d.process(charging(79), settings: settings, now: t0), [])
        XCTAssertEqual(d.process(charging(80), settings: settings, now: t0), [.arrive])
        XCTAssertEqual(d.process(charging(81), settings: settings, now: t0), [])
        XCTAssertEqual(d.process(battery(81), settings: settings, now: t0), [.depart])
        // Unplugged above thresholds: stays away.
        XCTAssertEqual(d.process(battery(80), settings: settings, now: t0), [])
        // Next charge can nudge again.
        XCTAssertEqual(d.process(charging(80), settings: settings, now: t0), [.arrive])
    }

    func testNudgeShooedStaysAwayUntilNextCharge() {
        var d = BatDirector()
        _ = d.process(charging(85), settings: settings, now: t0)
        _ = d.shoo(settings: settings, now: t0)
        XCTAssertNil(d.nextWake)
        XCTAssertEqual(d.process(charging(86), settings: settings, now: t0.addingTimeInterval(3600)), [])
        _ = d.process(battery(86), settings: settings, now: t0.addingTimeInterval(3700))
        XCTAssertEqual(d.process(charging(86), settings: settings, now: t0.addingTimeInterval(3800)), [.arrive])
    }

    func testShooAt20OrAboveLastsUntilNextThreshold() {
        let s = BatSettings(thresholds: [76, 10, 3], unplugAt: 80, shooDuration: 600)
        var d = BatDirector()
        XCTAssertEqual(d.process(battery(38), settings: s, now: t0), [.arrive])
        XCTAssertEqual(d.shoo(settings: s, now: t0), [.depart])
        XCTAssertNil(d.nextWake)
        // Long past the shoo duration, and dropping below 20%: still away.
        XCTAssertEqual(d.process(battery(25), settings: s, now: t0.addingTimeInterval(3600)), [])
        XCTAssertEqual(d.process(battery(15), settings: s, now: t0.addingTimeInterval(7200)), [])
        // Next threshold brings it back.
        XCTAssertEqual(d.process(battery(10), settings: s, now: t0.addingTimeInterval(7300)), [.arrive])
    }

    func testShooExactlyAt20IsNotTimed() {
        var d = BatDirector()
        _ = d.process(battery(20), settings: settings, now: t0)
        _ = d.shoo(settings: settings, now: t0)
        XCTAssertEqual(d.process(battery(20), settings: settings, now: t0.addingTimeInterval(600)), [])
    }

    func testShooAt19IsTimed() {
        var d = BatDirector()
        _ = d.process(battery(19), settings: settings, now: t0)
        _ = d.shoo(settings: settings, now: t0)
        XCTAssertEqual(d.nextWake, t0.addingTimeInterval(600))
    }

    func testNudgeDisabled() {
        var d = BatDirector()
        let off = BatSettings(thresholds: [20], unplugAt: nil, shooDuration: 600)
        XCTAssertEqual(d.process(charging(100), settings: off, now: t0), [])
    }

    func testNoShakeWhileCharging() {
        var d = BatDirector()
        _ = d.process(charging(90), settings: settings, now: t0)
        XCTAssertEqual(d.process(charging(89), settings: settings, now: t0), [])
    }

    func testRemovingThresholdWhilePresentSendsBatAway() {
        var d = BatDirector()
        _ = d.process(battery(15), settings: settings, now: t0)
        let only10 = BatSettings(thresholds: [10], unplugAt: 80, shooDuration: 600)
        XCTAssertEqual(d.process(battery(15), settings: only10, now: t0), [.depart])
    }
}
