import Foundation

/// A snapshot of the battery as read from the system.
public struct BatteryReading: Equatable {
    /// Charge level, 0–100.
    public var level: Int
    /// True when running on battery (charger unplugged).
    public var isOnBattery: Bool

    public init(level: Int, isOnBattery: Bool) {
        self.level = level
        self.isOnBattery = isOnBattery
    }
}

/// Decides when an alert should fire.
///
/// Rules (from the v1 spec):
/// - Only fires while unplugged.
/// - Fires when the level is at or below a threshold.
/// - Each threshold fires once per discharge.
/// - Plugging in resets all thresholds.
/// - Several thresholds crossed at once produce a single alert.
public struct AlertEngine: Equatable {
    /// Thresholds that already fired during the current discharge.
    public private(set) var fired: Set<Int>

    public init(fired: Set<Int> = []) {
        self.fired = fired
    }

    /// Feed a new reading. Returns the level to alert at, or nil if no alert should fire.
    public mutating func process(_ reading: BatteryReading, thresholds: [Int]) -> Int? {
        guard reading.isOnBattery else {
            fired.removeAll()
            return nil
        }

        let crossed = thresholds.filter { reading.level <= $0 && !fired.contains($0) }
        guard !crossed.isEmpty else { return nil }

        fired.formUnion(crossed)
        return reading.level
    }

    /// Forget fired thresholds that are no longer in the list, so re-adding one later works.
    public mutating func prune(to thresholds: [Int]) {
        fired.formIntersection(thresholds)
    }
}

public enum Thresholds {
    public static let defaults = [20, 10, 3]
    public static let validRange = 1...99

    /// Clamp to 1–99, drop duplicates, sort high to low.
    public static func normalize(_ values: [Int]) -> [Int] {
        Array(Set(values.filter { validRange.contains($0) })).sorted(by: >)
    }
}
