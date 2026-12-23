import Foundation

/// What the graph draws for some samples: few enough points to draw quickly, and a scale that fits them.
public struct HeartRateGraph: Equatable, Sendable {
    public struct Point: Identifiable, Equatable, Sendable {
        public let time: Date
        /// The average of the readings the point stands for.
        public let beatsPerMinute: Int
        /// The lowest and highest of them, so that a long graph doesn't hide a short time off target.
        public let range: ClosedRange<Int>
        /// Points in the same stretch are joined by a line; a gap in the readings starts a new one.
        public let stretch: Int
        /// Whether the point is alone in its stretch, so that no line would show it.
        public internal(set) var isAlone: Bool

        public var id: Date { time }
    }

    /// The most seconds between readings that still count as continuous.
    static let longestPause: TimeInterval = 10

    public let points: [Point]
    /// The lowest and highest heart rate on the graph's scale, in tens.
    public let scale: ClosedRange<Int>

    /// - Parameter maximumPoints: About how many points to draw across the interval.
    public init(samples: [HeartRateSample], in interval: DateInterval, target: TargetRange?, maximumPoints: Int = 300) {
        points = Self.points(samples, bucket: max(1, (interval.duration / Double(maximumPoints)).rounded(.up)))
        scale = Self.scale(points: points, target: target)
    }

    private static func points(_ samples: [HeartRateSample], bucket: TimeInterval) -> [Point] {
        var points: [Point] = []
        var stretch = 0
        var lastTime: Date?
        var index = samples.startIndex
        while index < samples.endIndex {
            // Buckets sit at fixed times, so the line keeps its shape as the graph moves along with the present.
            let number = (samples[index].time.timeIntervalSince1970 / bucket).rounded(.down)
            let firstTime = samples[index].time
            var total = 0, count = 0
            var lowest = Int.max, highest = Int.min
            var bucketEnd = firstTime
            while index < samples.endIndex,
                  (samples[index].time.timeIntervalSince1970 / bucket).rounded(.down) == number {
                total += samples[index].beatsPerMinute
                lowest = min(lowest, samples[index].beatsPerMinute)
                highest = max(highest, samples[index].beatsPerMinute)
                count += 1
                bucketEnd = samples[index].time
                index += 1
            }
            let pause = lastTime.map { firstTime.timeIntervalSince($0) } ?? 0
            let isNewStretch = lastTime == nil || pause > max(longestPause, bucket)
            if isNewStretch {
                stretch += 1
            } else {
                points[points.count - 1].isAlone = false
            }
            points.append(Point(
                time: Date(timeIntervalSince1970: (number + 0.5) * bucket),
                beatsPerMinute: Int((Double(total) / Double(count)).rounded()),
                range: lowest...highest,
                stretch: stretch,
                isAlone: isNewStretch
            ))
            lastTime = bucketEnd
        }
        return points
    }

    private static func scale(points: [Point], target: TargetRange?) -> ClosedRange<Int> {
        var values = points.flatMap { [$0.range.lowerBound, $0.range.upperBound] }
        if let target { values += [target.low, target.high] }
        guard let lowest = values.min(), let highest = values.max() else { return 40...120 }
        let bottom = max(0, (lowest - 5) / 10 * 10)
        let top = (highest + 14) / 10 * 10
        return bottom...max(top, bottom + 40)
    }
}
