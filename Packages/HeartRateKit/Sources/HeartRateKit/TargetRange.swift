/// The heart rates the person wants to stay between, both included.
public struct TargetRange: Equatable, Sendable {
    /// Every heart rate that can be chosen.
    public static let allowed = 40...220
    /// The least the top can be above the bottom.
    public static let minimumWidth = 5
    /// Where the wheels start before a target is set. Only a starting point, never applied by itself.
    public static let suggested = TargetRange(low: 90, high: 110)

    public private(set) var low: Int
    public private(set) var high: Int

    /// Makes a range that is always valid: both ends are allowed, and `high` moves up if it is too close to `low`.
    public init(low: Int, high: Int) {
        let highestLow = Self.allowed.upperBound - Self.minimumWidth
        self.low = min(max(low, Self.allowed.lowerBound), highestLow)
        self.high = min(max(high, self.low + Self.minimumWidth), Self.allowed.upperBound)
    }

    public func status(of beatsPerMinute: Int) -> TargetStatus {
        if beatsPerMinute < low { return .below }
        if beatsPerMinute > high { return .above }
        return .within
    }
}

public enum TargetStatus: CaseIterable, Sendable {
    case below, within, above
}

/// A target while the person is choosing it, one end at a time.
///
/// Raising the lowest can push the highest up. The highest they chose is remembered, so lowering the lowest again
/// brings it back instead of leaving the target higher than they meant.
public struct TargetChoice: Equatable, Sendable {
    private var chosenHigh: Int
    public private(set) var range: TargetRange

    public init(_ range: TargetRange) {
        self.range = range
        chosenHigh = range.high
    }

    public mutating func setLow(_ low: Int) {
        range = TargetRange(low: low, high: chosenHigh)
    }

    public mutating func setHigh(_ high: Int) {
        // A wheel can report the value it was pushed to, which nobody chose.
        guard high != range.high else { return }
        chosenHigh = high
        range = TargetRange(low: range.low, high: high)
    }
}
