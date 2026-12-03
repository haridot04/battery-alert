import Foundation

/// What the bat on screen should do next.
public enum BatCommand: Equatable {
    case arrive
    case shake
    case depart
}

public struct BatSettings: Equatable {
    public var thresholds: [Int]
    /// While plugged in, summon the bat at or above this level. nil turns the nudge off.
    public var unplugAt: Int?
    public var shooDuration: TimeInterval

    public init(thresholds: [Int], unplugAt: Int?, shooDuration: TimeInterval) {
        self.thresholds = thresholds
        self.unplugAt = unplugAt
        self.shooDuration = shooDuration
    }
}

/// Decides when the bat arrives, shakes and leaves. Pure logic, no UI.
///
/// - Low battery: unplugged and at or below a threshold. Each threshold summons it once per
///   discharge; several crossed at once summon it once. Plugging in sends it away and resets.
/// - Unplug nudge: plugged in and at or above `unplugAt`. Once per charge; unplugging sends it away.
/// - While present on battery, every drop in level makes it shake (once per reading).
/// - Shoo sends it away. Below 20% it returns after `shooDuration` if still wanted; at or above
///   20% it stays away until the next threshold is crossed. A new threshold always brings it back.
public struct BatDirector: Equatable {
    public private(set) var engine: AlertEngine
    public private(set) var nudgeFired: Bool
    public private(set) var isPresent = false
    public private(set) var shooedUntil: Date?
    private var lastLevel: Int?

    public init(fired: Set<Int> = [], nudgeFired: Bool = false) {
        self.engine = AlertEngine(fired: fired)
        self.nudgeFired = nudgeFired
    }

    /// When the app should call `process` again even without a battery change (shoo return).
    public var nextWake: Date? {
        guard !isPresent, let until = shooedUntil, until != .distantFuture else { return nil }
        return until
    }

    public mutating func process(_ reading: BatteryReading, settings: BatSettings, now: Date) -> [BatCommand] {
        defer { lastLevel = reading.level }
        var commands: [BatCommand] = []

        // Low battery (AlertEngine resets itself when plugged in).
        let newLow = engine.process(reading, thresholds: settings.thresholds) != nil
        engine.prune(to: settings.thresholds)

        // Unplug nudge, once per charge.
        var newNudge = false
        if reading.isOnBattery {
            nudgeFired = false
        } else if let unplugAt = settings.unplugAt, reading.level >= unplugAt, !nudgeFired {
            nudgeFired = true
            newNudge = true
        }
        if settings.unplugAt == nil { nudgeFired = false }

        let wanted = reading.isOnBattery ? !engine.fired.isEmpty : nudgeFired

        if isPresent {
            if !wanted {
                isPresent = false
                commands.append(.depart)
            } else if reading.isOnBattery, let last = lastLevel, reading.level < last {
                commands.append(.shake)
            }
        } else if wanted {
            let shooExpired = shooedUntil.map { now >= $0 } ?? true
            if newLow || newNudge || shooExpired {
                isPresent = true
                commands.append(.arrive)
            }
        }

        if !wanted || isPresent { shooedUntil = nil }
        return commands
    }

    /// Below this level a shoo is only temporary: the bat returns after `shooDuration`.
    /// At or above it, a shoo lasts until the next threshold is crossed (or the next charge).
    public static let shooReturnBelow = 20

    /// User clicked the bat (or the Shoo button).
    public mutating func shoo(settings: BatSettings, now: Date) -> [BatCommand] {
        guard isPresent else { return [] }
        isPresent = false
        if let level = lastLevel, level < Self.shooReturnBelow {
            shooedUntil = now.addingTimeInterval(settings.shooDuration)
        } else {
            shooedUntil = .distantFuture
        }
        return [.depart]
    }
}
