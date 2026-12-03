import Foundation

/// Copy pools from copy.json (Thought Bubble handoff).
public enum BubblePool: String, CaseIterable, Codable {
    case polite, needy, dramatic, shake, full, bye
}

/// The bubble's offset shadow colour.
public enum BubbleTone: Equatable {
    case amber, red
}

public struct BubbleLine: Equatable {
    public var text: String
    public var tone: BubbleTone

    public init(text: String, tone: BubbleTone) {
        self.text = text
        self.tone = tone
    }
}

/// Picks what the bat says.
///
/// - Arrival at a threshold above 10%: polite, amber. 4–10%: needy, amber. 3% or below: dramatic, red.
/// - 80% unplug nudge: full, amber.
/// - While perched, a new threshold switches to that threshold's pool. Otherwise drops switch to a
///   shake line at most once every 3% lost (the shake animation itself plays on every drop).
/// - Plugged in: bye, same tone.
/// - Lines are random, never the same line twice in a row.
public struct BubbleBrain {
    public static let shakeLineEvery = 3

    public let copy: [BubblePool: [String]]
    public private(set) var lastText: String?
    public private(set) var tone: BubbleTone = .amber
    private var lineLevel: Int?
    private let random: (Int) -> Int

    public init(copy: [BubblePool: [String]], random: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.copy = copy
        self.random = random
    }

    /// Parses copy.json: `{ "polite": ["…", …], … }`. Unknown keys are ignored.
    public static func loadCopy(from data: Data) throws -> [BubblePool: [String]] {
        let raw = try JSONDecoder().decode([String: [String]].self, from: data)
        var result: [BubblePool: [String]] = [:]
        for (key, lines) in raw {
            if let pool = BubblePool(rawValue: key) { result[pool] = lines }
        }
        return result
    }

    public static func pool(forThreshold threshold: Int) -> (BubblePool, BubbleTone) {
        if threshold <= 3 { return (.dramatic, .red) }
        if threshold <= 10 { return (.needy, .amber) }
        return (.polite, .amber)
    }

    /// The bat arrives. `threshold` is the lowest crossed threshold, or nil for the unplug nudge.
    public mutating func arrive(threshold: Int?, level: Int) -> BubbleLine {
        let (pool, newTone) = threshold.map(Self.pool(forThreshold:)) ?? (.full, .amber)
        tone = newTone
        lineLevel = level
        return line(from: pool)
    }

    /// The level dropped while perched. Returns a new line, or nil to keep the current one.
    public mutating func drop(level: Int, newThreshold: Int?) -> BubbleLine? {
        if let newThreshold {
            return arrive(threshold: newThreshold, level: level)
        }
        guard let last = lineLevel, last - level >= Self.shakeLineEvery else { return nil }
        lineLevel = level
        return line(from: .shake)
    }

    /// Plugged in, as the bat takes off.
    public mutating func bye() -> BubbleLine {
        lineLevel = nil
        return line(from: .bye)
    }

    private mutating func line(from pool: BubblePool) -> BubbleLine {
        let lines = copy[pool] ?? []
        let candidates = lines.count > 1 ? lines.filter { $0 != lastText } : lines
        let text = candidates.isEmpty ? "" : candidates[random(candidates.count)]
        lastText = text
        return BubbleLine(text: text, tone: tone)
    }
}
