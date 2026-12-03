import XCTest
@testable import BatteryAlertCore

final class AlertEngineTests: XCTestCase {
    let thresholds = [20, 10, 3]

    func testNoAlertAboveThresholds() {
        var engine = AlertEngine()
        XCTAssertNil(engine.process(.init(level: 50, isOnBattery: true), thresholds: thresholds))
    }

    func testFiresAtThreshold() {
        var engine = AlertEngine()
        XCTAssertEqual(engine.process(.init(level: 20, isOnBattery: true), thresholds: thresholds), 20)
    }

    func testFiresOncePerThreshold() {
        var engine = AlertEngine()
        XCTAssertEqual(engine.process(.init(level: 20, isOnBattery: true), thresholds: thresholds), 20)
        XCTAssertNil(engine.process(.init(level: 19, isOnBattery: true), thresholds: thresholds))
        XCTAssertNil(engine.process(.init(level: 11, isOnBattery: true), thresholds: thresholds))
        XCTAssertEqual(engine.process(.init(level: 10, isOnBattery: true), thresholds: thresholds), 10)
        XCTAssertNil(engine.process(.init(level: 9, isOnBattery: true), thresholds: thresholds))
    }

    func testNeverFiresWhilePluggedIn() {
        var engine = AlertEngine()
        XCTAssertNil(engine.process(.init(level: 2, isOnBattery: false), thresholds: thresholds))
    }

    func testPluggingInResets() {
        var engine = AlertEngine()
        XCTAssertEqual(engine.process(.init(level: 15, isOnBattery: true), thresholds: thresholds), 15)
        XCTAssertNil(engine.process(.init(level: 16, isOnBattery: false), thresholds: thresholds))
        XCTAssertTrue(engine.fired.isEmpty)
        XCTAssertEqual(engine.process(.init(level: 16, isOnBattery: true), thresholds: thresholds), 16)
    }

    func testMultipleCrossedAtOnceGiveOneAlert() {
        // e.g. after sleep the level jumps from 25% to 2%
        var engine = AlertEngine()
        XCTAssertNil(engine.process(.init(level: 25, isOnBattery: true), thresholds: thresholds))
        XCTAssertEqual(engine.process(.init(level: 2, isOnBattery: true), thresholds: thresholds), 2)
        XCTAssertEqual(engine.fired, [20, 10, 3])
        XCTAssertNil(engine.process(.init(level: 1, isOnBattery: true), thresholds: thresholds))
    }

    func testPruneAllowsReaddedThreshold() {
        var engine = AlertEngine()
        _ = engine.process(.init(level: 15, isOnBattery: true), thresholds: [20])
        engine.prune(to: [])
        XCTAssertEqual(engine.process(.init(level: 15, isOnBattery: true), thresholds: [20]), 15)
    }

    func testNormalize() {
        XCTAssertEqual(Thresholds.normalize([3, 20, 10, 20, 0, 100, 99]), [99, 20, 10, 3])
    }
}
