import Foundation

/// A heart rate at a moment, to the second.
public struct HeartRateSample: Equatable, Sendable {
    public let time: Date
    public let beatsPerMinute: Int

    public init(time: Date, beatsPerMinute: Int) {
        self.time = time
        self.beatsPerMinute = beatsPerMinute
    }
}

/// The lowest, average and highest heart rate of some samples.
public struct HeartRateSummary: Equatable, Sendable {
    public let lowest: Int
    public let average: Int
    public let highest: Int

    /// Returns `nil` when there is nothing to summarize.
    public init?(_ samples: some Collection<HeartRateSample>) {
        guard let first = samples.first else { return nil }
        var low = first.beatsPerMinute, high = low, total = 0
        for sample in samples {
            low = min(low, sample.beatsPerMinute)
            high = max(high, sample.beatsPerMinute)
            total += sample.beatsPerMinute
        }
        lowest = low
        highest = high
        average = Int((Double(total) / Double(samples.count)).rounded())
    }
}
