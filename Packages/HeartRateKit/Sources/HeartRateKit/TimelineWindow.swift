import Foundation

/// How much time the graph shows.
public enum TimelineSpan: String, CaseIterable, Sendable {
    case tenMinutes, hour, day

    /// The length of the graph, or `nil` for a calendar day, whose length varies.
    var duration: TimeInterval? {
        switch self {
        case .tenMinutes: 600
        case .hour: 3_600
        case .day: nil
        }
    }

    /// The part of `interval` worth drawing. A day is cut down to the hours that have readings, because half an hour of
    /// exercise would be a scribble in a whole one.
    public func visibleInterval(
        of interval: DateInterval, samples: [HeartRateSample], calendar: Calendar = .current
    ) -> DateInterval {
        guard self == .day, let first = samples.first, let last = samples.last,
              let firstHour = calendar.dateInterval(of: .hour, for: first.time),
              let lastHour = calendar.dateInterval(of: .hour, for: last.time) else { return interval }
        let shortest: TimeInterval = 2 * 3_600
        let end = min(max(lastHour.end, firstHour.start.addingTimeInterval(shortest)), interval.end)
        let start = max(min(firstHour.start, end.addingTimeInterval(-shortest)), interval.start)
        return DateInterval(start: start, end: end)
    }

    /// The round times to label under the graph. A label sits to the right of its time, so times too near the right
    /// edge for one are left out.
    public func labeledTimes(in interval: DateInterval, calendar: Calendar = .current) -> [Date] {
        let times: [Date] = switch self {
        case .tenMinutes: Self.times(everyMinutes: 2, in: interval, calendar: calendar)
        case .hour: Self.times(everyMinutes: 15, in: interval, calendar: calendar)
        case .day: Self.times(everyHours: Self.hoursBetweenLabels(in: interval), in: interval, calendar: calendar)
        }
        let labelWidth = interval.duration * 0.14
        return times.filter { $0 >= interval.start && $0 <= interval.end.addingTimeInterval(-labelWidth) }
    }

    private static func hoursBetweenLabels(in interval: DateInterval) -> Int {
        switch interval.duration / 3_600 {
        case ...4: 1
        case ...8: 2
        case ...14: 3
        default: 6
        }
    }

    /// Times counted from a full hour, which stay right when the clocks change in between.
    private static func times(everyMinutes minutes: Int, in interval: DateInterval, calendar: Calendar) -> [Date] {
        guard let hour = calendar.dateInterval(of: .hour, for: interval.start) else { return [] }
        return Array(stride(from: hour.start, through: interval.end, by: Double(minutes * 60)))
    }

    /// Times on the clock, such as 6 AM and noon, also on a day when the clocks change.
    private static func times(everyHours hours: Int, in interval: DateInterval, calendar: Calendar) -> [Date] {
        stride(from: 0, to: 24, by: hours).compactMap { hour in
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: interval.start)
        }
    }
}

/// The stretch of time the graph shows: up to now, or some earlier time the person went back to.
public struct TimelineWindow: Equatable, Sendable {
    public private(set) var span: TimelineSpan
    /// The end of the graph (for a day, a moment in it), or `nil` while it follows the present.
    private var anchor: Date?

    public init(span: TimelineSpan) {
        self.span = span
    }

    /// Shows more or less time around the same readings. Today's graph is always the present one.
    public mutating func show(
        _ span: TimelineSpan, in history: HeartRateHistory, now: Date, calendar: Calendar = .current
    ) {
        if let end = anchor, span != self.span {
            let shown = interval(now: now, calendar: calendar)
            let last = history.lastSample(before: end).flatMap { $0.time >= shown.start ? $0.time : nil }
            if span == .day {
                // The day of the readings on screen, which can be the day before the one the graph ends in.
                anchor = last ?? end.addingTimeInterval(-1)
            } else if self.span == .day {
                // A graph leaves out the moment it ends, and this one is to include the day's last reading.
                anchor = end.addingTimeInterval(1)
            } else if let duration = span.duration, let last, last < end.addingTimeInterval(-duration) {
                // The readings on screen all come before the end of the longer graph that a shorter one would show.
                anchor = last.addingTimeInterval(1)
            }
        }
        self.span = span
        if span == .day { anchorToNowIfToday(now: now, calendar: calendar) }
    }

    private mutating func anchorToNowIfToday(now: Date, calendar: Calendar) {
        if let anchor, calendar.isDate(anchor, inSameDayAs: now) { self.anchor = nil }
    }

    public var isLive: Bool {
        anchor == nil
    }

    public func interval(now: Date, calendar: Calendar = .current) -> DateInterval {
        let end = anchor ?? now
        if let duration = span.duration {
            return DateInterval(start: end.addingTimeInterval(-duration), duration: duration)
        }
        return calendar.dateInterval(of: .day, for: end) ?? DateInterval(start: end, duration: 86_400)
    }

    /// Goes back one graph, or further, to the last time there was a reading. Does nothing when there is none.
    public mutating func goEarlier(in history: HeartRateHistory, now: Date, calendar: Calendar = .current) {
        let start = interval(now: now, calendar: calendar).start
        guard let sample = history.lastSample(before: start) else { return }
        if let duration = span.duration, sample.time >= start.addingTimeInterval(-duration) {
            anchor = start
        } else {
            anchor = span == .day ? sample.time : sample.time.addingTimeInterval(1)
        }
    }

    /// The time he may have spent looking back, which Later makes up for by going to the present.
    private static let timeLookingBack: TimeInterval = 180

    /// Goes forward one graph, or further, to the next reading, and back to the present after the last one.
    public mutating func goLater(in history: HeartRateHistory, now: Date, calendar: Calendar = .current) {
        let end = interval(now: now, calendar: calendar).end
        guard let sample = history.firstSample(atOrAfter: end) else { return goToNow() }
        if let duration = span.duration {
            let next = end.addingTimeInterval(duration)
            let newEnd = sample.time < next ? next : sample.time.addingTimeInterval(duration)
            // A graph ending a few seconds ago would look like the present but stand still.
            let hasCaughtUp = newEnd >= now || (
                newEnd >= now.addingTimeInterval(-Self.timeLookingBack)
                    && history.isContinuous(from: sample.time, into: now.addingTimeInterval(-duration))
            )
            anchor = hasCaughtUp ? nil : newEnd
        } else {
            // The day's last reading, as going back does, so that a shorter graph then shows how the day ended.
            let day = calendar.dateInterval(of: .day, for: sample.time)
            anchor = day.flatMap { history.lastSample(before: $0.end) }?.time ?? sample.time
            anchorToNowIfToday(now: now, calendar: calendar)
        }
    }

    public mutating func goToNow() {
        anchor = nil
    }
}

private extension HeartRateHistory {
    /// Whether the readings from `start` go on without a pause into a graph that starts at `graphStart`, so that the
    /// graph leaves out only the beginning of what it shows. True too when there are none before the graph.
    func isContinuous(from start: Date, into graphStart: Date) -> Bool {
        guard start < graphStart else { return true }
        guard let firstInGraph = firstSample(atOrAfter: graphStart) else { return false }
        let times = samples(in: DateInterval(start: start, end: graphStart)).map(\.time) + [firstInGraph.time]
        return zip(times, times.dropFirst()).allSatisfy { $1.timeIntervalSince($0) <= HeartRateGraph.longestPause }
    }
}
