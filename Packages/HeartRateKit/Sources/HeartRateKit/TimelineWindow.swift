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

    /// The round times to label under the graph. A label sits to the right of its time, so times too near the right
    /// edge for one are left out.
    public func labeledTimes(in interval: DateInterval, calendar: Calendar = .current) -> [Date] {
        let labelWidth = interval.duration * 0.14
        let minutes = switch self {
        case .tenMinutes: 2
        case .hour: 15
        case .day: 360
        }
        guard let day = calendar.dateInterval(of: .day, for: interval.start) else { return [] }
        // Two days, because an hour can run past midnight.
        return (0...(2 * 1_440 / minutes)).compactMap { step in
            let (hour, minute) = (step * minutes).quotientAndRemainder(dividingBy: 60)
            return calendar.date(byAdding: DateComponents(day: hour / 24, hour: hour % 24, minute: minute), to: day.start)
        }
        .filter { $0 >= interval.start && $0 <= interval.end.addingTimeInterval(-labelWidth) }
    }
}

/// The stretch of time the graph shows: up to now, or some earlier time the person went back to.
public struct TimelineWindow: Equatable, Sendable {
    public var span: TimelineSpan
    /// The end of the graph (for a day, a moment in it), or `nil` while it follows the present.
    private var anchor: Date?

    public init(span: TimelineSpan) {
        self.span = span
    }

    public func isLive(now: Date, calendar: Calendar = .current) -> Bool {
        guard let anchor else { return true }
        return span == .day && calendar.isDate(anchor, inSameDayAs: now)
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

    /// Goes forward one graph, or further, to the next reading, and back to the present after the last one.
    public mutating func goLater(in history: HeartRateHistory, now: Date, calendar: Calendar = .current) {
        let end = interval(now: now, calendar: calendar).end
        guard let sample = history.firstSample(atOrAfter: end) else { return goToNow() }
        let newAnchor: Date
        if let duration = span.duration {
            let next = end.addingTimeInterval(duration)
            newAnchor = sample.time < next ? next : sample.time.addingTimeInterval(duration)
        } else {
            newAnchor = sample.time
        }
        anchor = newAnchor < now ? newAnchor : nil
    }

    public mutating func goToNow() {
        anchor = nil
    }
}
