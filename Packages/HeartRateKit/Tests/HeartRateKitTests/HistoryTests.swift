import Foundation
@testable import HeartRateKit
import Testing

/// A history in a folder of its own, deleted with the test.
final class TemporaryHistory {
    let directory = FileManager.default.temporaryDirectory.appending(path: "history-\(UUID().uuidString)")
    lazy var history = open()

    func open() -> HeartRateHistory { try! HeartRateHistory(directory: directory) }

    func record(_ beats: Int = 80, at times: some Sequence<Double>) throws {
        for time in times { try history.append(.at(time, beats)) }
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

extension HeartRateSample {
    static func at(_ seconds: Double, _ beats: Int = 80) -> Self {
        Self(time: Date(timeIntervalSince1970: seconds), beatsPerMinute: beats)
    }
}

private let midnight = 1_800_057_600.0  // a UTC day's start

@Suite struct HistoryTests {
    let temporary = TemporaryHistory()

    @Test("Readings are there after the app is opened again, across midnight")
    func persists() throws {
        let samples = [HeartRateSample.at(midnight - 1, 70), .at(midnight, 71), .at(midnight + 1, 300)]
        for sample in samples { try temporary.history.append(sample) }
        let whole = DateInterval(start: samples[0].time, duration: 10)
        #expect(temporary.open().samples(in: whole) == samples)
    }

    @Test("An interval includes its start and not its end")
    func interval() throws {
        try temporary.record(at: [100, 101, 102])
        let found = temporary.history.samples(in: DateInterval(start: .init(timeIntervalSince1970: 100), duration: 2))
        #expect(found == [.at(100), .at(101)])
    }

    @Test("Finds the nearest reading on either side, days away")
    func neighbors() throws {
        try temporary.record(at: [100, 200, midnight])
        let history = temporary.open()
        #expect(history.lastSample(before: .init(timeIntervalSince1970: midnight)) == .at(200))
        #expect(history.lastSample(before: .init(timeIntervalSince1970: 100)) == nil)
        #expect(history.firstSample(atOrAfter: .init(timeIntervalSince1970: 201)) == .at(midnight))
        #expect(history.firstSample(atOrAfter: .init(timeIntervalSince1970: midnight + 1)) == nil)
    }

    @Test("A record cut short by a crash is dropped, and later ones are still read")
    func repairsTornRecord() throws {
        try temporary.record(at: [100])
        let file = temporary.directory.appending(path: "0.heartrate")
        var data = try Data(contentsOf: file)
        data.append(contentsOf: [1, 2, 3])
        try data.write(to: file)

        try temporary.open().append(.at(101, 90))
        let all = temporary.open().samples(in: DateInterval(start: .init(timeIntervalSince1970: 0), duration: 1_000))
        #expect(all == [.at(100), .at(101, 90)])
    }

    @Test("Setting the clock back keeps the readings in order")
    func clockSetBack() throws {
        try temporary.record(at: [100, 200, 150])
        let all = DateInterval(start: .init(timeIntervalSince1970: 0), duration: 1_000)
        #expect(temporary.history.samples(in: all) == [.at(100), .at(150), .at(200)])
        #expect(temporary.open().samples(in: all) == [.at(100), .at(150), .at(200)])
    }

    @Test func summary() throws {
        let summary = try #require(HeartRateSummary([.at(1, 60), .at(2, 61), .at(3, 100)]))
        #expect((summary.lowest, summary.average, summary.highest) == (60, 74, 100))
        #expect(HeartRateSummary([HeartRateSample]()) == nil)
    }
}

@Suite struct TimelineWindowTests {
    let temporary = TemporaryHistory()
    let now = Date(timeIntervalSince1970: midnight + 50_000)
    var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test("Follows the present until the person goes back")
    func live() {
        let window = TimelineWindow(span: .tenMinutes)
        #expect(window.isLive)
        #expect(window.interval(now: now).end == now)
        #expect(window.interval(now: now).duration == 600)
    }

    @Test("Earlier steps one graph back while the readings go on")
    func stepsBack() throws {
        try temporary.record(at: stride(from: midnight + 48_000, to: midnight + 50_000, by: 10))
        var window = TimelineWindow(span: .tenMinutes)
        window.goEarlier(in: temporary.history, now: now)
        #expect(window.interval(now: now).end == now.addingTimeInterval(-600))
        // He looked at it for two minutes, while the readings went on.
        let later = now.addingTimeInterval(120)
        try temporary.record(at: stride(from: midnight + 50_000, to: midnight + 50_120, by: 10))
        window.goLater(in: temporary.history, now: later)
        #expect(window.isLive)
    }

    @Test("Later goes one graph at a time from further back")
    func laterOneAtATime() throws {
        try temporary.record(at: stride(from: midnight + 46_000, to: midnight + 50_000, by: 10))
        var window = TimelineWindow(span: .tenMinutes)
        for _ in 0..<3 { window.goEarlier(in: temporary.history, now: now) }
        window.goLater(in: temporary.history, now: now)
        #expect(window.interval(now: now).end == now.addingTimeInterval(-1_200))
        #expect(!window.isLive)
    }

    @Test("Later shows every session on the way back to the present", arguments: [
        (.tenMinutes, 700), (.tenMinutes, 850), (.tenMinutes, 1_500),
        (.hour, 3_700), (.hour, 5_100), (.hour, 9_000),
    ] as [(TimelineSpan, Double)])
    func laterMissesNothing(span: TimelineSpan, secondsAgo: Double) throws {
        let sessions = [midnight - 50_000, midnight + 50_000 - secondsAgo]
        for start in sessions { try temporary.record(at: stride(from: start, to: start + 600, by: 10)) }
        var window = TimelineWindow(span: span)
        while true {
            let before = window
            window.goEarlier(in: temporary.history, now: now)
            if window == before { break }
        }
        var seen = Set(temporary.history.samples(in: window.interval(now: now)).map(\.time))
        while !window.isLive {
            window.goLater(in: temporary.history, now: now)
            seen.formUnion(temporary.history.samples(in: window.interval(now: now)).map(\.time))
        }
        // At most the few minutes that Later makes up for, and never a whole session.
        #expect(seen.count >= 120 - 18)
    }

    @Test("Later shows some of every session, however short and whatever the time is now", arguments: [
        TimelineSpan.tenMinutes, .hour,
    ])
    func laterShowsShortSessions(span: TimelineSpan) throws {
        let sessions = [-50_000.0, 0, 660, 3_660, 4_000].map { midnight + $0 }
        for start in sessions { try temporary.record(at: stride(from: start, to: start + 60, by: 10)) }
        for seconds in stride(from: 4_060.0, to: 9_000, by: 10) {
            let now = Date(timeIntervalSince1970: midnight + seconds)
            var window = TimelineWindow(span: span)
            for _ in 0..<10 { window.goEarlier(in: temporary.history, now: now) }
            var seen = Set(temporary.history.samples(in: window.interval(now: now)).map(\.time))
            while !window.isLive {
                window.goLater(in: temporary.history, now: now)
                seen.formUnion(temporary.history.samples(in: window.interval(now: now)).map(\.time))
            }
            let missed = sessions.filter { start in
                !seen.contains { (start..<start + 60).contains($0.timeIntervalSince1970) }
            }
            #expect(missed.isEmpty, "at \(seconds)")
        }
    }

    @Test("Later goes to the present when readings began a little over one graph ago and still go on")
    func laterIntoLongReading() throws {
        try temporary.record(at: [midnight - 50_000])
        try temporary.record(at: stride(from: midnight + 49_395, through: midnight + 50_000, by: 1))
        var window = TimelineWindow(span: .tenMinutes)
        for _ in 0..<2 { window.goEarlier(in: temporary.history, now: now) }
        #expect(temporary.history.samples(in: window.interval(now: now)) == [.at(midnight - 50_000)])
        window.goLater(in: temporary.history, now: now)
        #expect(window.isLive)
    }

    @Test("Going from an hour to ten minutes keeps readings on screen", arguments: [true, false])
    func hourToTenMinutes(goingBack: Bool) throws {
        try temporary.record(at: [midnight - 50_000])
        try temporary.record(at: stride(from: midnight + 40_000, to: midnight + 41_200, by: 1))
        var window = TimelineWindow(span: .hour)
        // Going back, the hour ends with the last reading or later; coming forward, it starts with the first one.
        let now = Date(timeIntervalSince1970: midnight + 45_700)
        window.goEarlier(in: temporary.history, now: now)
        if !goingBack {
            window.goEarlier(in: temporary.history, now: now)
            window.goLater(in: temporary.history, now: now)
        }
        #expect(temporary.history.samples(in: window.interval(now: now)).count == 1_200)
        window.show(.tenMinutes, in: temporary.history, now: now)
        #expect(temporary.history.samples(in: window.interval(now: now)).count == 600)
    }

    @Test("A shorter graph shows all of a day's last session, and Later then goes on to the next")
    func dayToHour() throws {
        let yesterday = midnight - 40_000
        try temporary.record(at: stride(from: yesterday, to: yesterday + 1_200, by: 1))
        try temporary.record(at: stride(from: midnight + 30_000, to: midnight + 31_200, by: 1))
        var window = TimelineWindow(span: .day)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        window.show(.hour, in: temporary.history, now: now, calendar: utc)
        #expect(temporary.history.samples(in: window.interval(now: now)).count == 1_200)
        window.goLater(in: temporary.history, now: now, calendar: utc)
        #expect(temporary.history.samples(in: window.interval(now: now)).first == .at(midnight + 30_000))
    }

    @Test("Choosing Day keeps to the day of the readings on screen", arguments: [-2_400.0, -1])
    func dayAcrossMidnight(lastReading: Double) throws {
        try temporary.record(at: [midnight + lastReading])
        let now = Date(timeIntervalSince1970: midnight + 4_200)
        var window = TimelineWindow(span: .hour)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        window.show(.day, in: temporary.history, now: now, calendar: utc)
        #expect(!window.isLive)
        #expect(temporary.history.samples(in: window.interval(now: now, calendar: utc)).count == 1)
    }

    @Test("Earlier and Later skip the time with no readings")
    func skipsGaps() throws {
        try temporary.record(at: [100, 101])
        try temporary.record(at: [midnight, midnight + 1])
        var window = TimelineWindow(span: .hour)
        window.goEarlier(in: temporary.history, now: now)
        #expect(temporary.history.samples(in: window.interval(now: now)) == [.at(midnight), .at(midnight + 1)])
        window.goEarlier(in: temporary.history, now: now)
        #expect(temporary.history.samples(in: window.interval(now: now)) == [.at(100), .at(101)])
        window.goLater(in: temporary.history, now: now)
        #expect(temporary.history.samples(in: window.interval(now: now)) == [.at(midnight), .at(midnight + 1)])
        window.goLater(in: temporary.history, now: now)
        #expect(window.isLive)
    }

    @Test("Later comes back to the present day, and a shorter graph then shows the present")
    func laterToToday() throws {
        try temporary.record(at: [midnight - 40_000, midnight + 1_000, midnight + 49_990])
        var window = TimelineWindow(span: .day)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        #expect(!window.isLive)
        window.goLater(in: temporary.history, now: now, calendar: utc)
        #expect(window.isLive)
        window.show(.tenMinutes, in: temporary.history, now: now, calendar: utc)
        #expect(window.interval(now: now).end == now)
    }

    @Test("Later to an earlier day lands on its last reading")
    func laterToEarlierDay() throws {
        let day = 86_400.0
        try temporary.record(at: [midnight - 3 * day, midnight - 2 * day + 100, midnight - 2 * day + 9_000])
        var window = TimelineWindow(span: .day)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        window.goLater(in: temporary.history, now: now, calendar: utc)
        window.show(.hour, in: temporary.history, now: now, calendar: utc)
        #expect(temporary.history.samples(in: window.interval(now: now)) == [.at(midnight - 2 * day + 9_000)])
    }

    @Test("Choosing Day while looking at earlier today returns to the present")
    func dayFromEarlierToday() throws {
        try temporary.record(at: [midnight + 100])
        var window = TimelineWindow(span: .tenMinutes)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        #expect(!window.isLive)
        window.show(.day, in: temporary.history, now: now, calendar: utc)
        #expect(window.isLive)
    }

    @Test("A day is cut down to the hours with readings, and at least two", arguments: [
        ([30_000.0, 31_000], 28_800.0, 36_000.0),      // 8:20 to 8:36 shows 8 to 10
        ([30_000, 61_000], 28_800, 61_200),            // 8:20 and 16:56 shows 8 to 17
        ([85_000], 79_200, 86_400),                    // 23:36 shows 22 to 24
        ([], 0, 86_400),
    ] as [([Double], Double, Double)])
    func visibleHours(readings: [Double], start: Double, end: Double) {
        let day = TimelineWindow(span: .day).interval(now: now, calendar: utc)
        let visible = TimelineSpan.day.visibleInterval(of: day, samples: readings.map { .at(midnight + $0) }, calendar: utc)
        #expect(visible.start.timeIntervalSince1970 - midnight == start)
        #expect(visible.end.timeIntervalSince1970 - midnight == end)
    }

    @Test("Labels round times that leave room for a label", arguments: [
        (.tenMinutes, 50_000.0, [49_440, 49_560, 49_680, 49_800]),  // 13:43:20 to 13:53:20
        (.hour, 3_000, [0, 900, 1_800]),                    // across midnight
        (.day, 50_000, [0, 21_600, 43_200, 64_800]),
    ] as [(TimelineSpan, Double, [Double])])
    func labels(span: TimelineSpan, end: Double, expected: [Double]) {
        let interval = TimelineWindow(span: span).interval(now: Date(timeIntervalSince1970: midnight + end), calendar: utc)
        #expect(span.labeledTimes(in: interval, calendar: utc).map { $0.timeIntervalSince1970 - midnight } == expected)
    }

    @Test("Labels stay on the clock's round times when the clocks change", arguments: [
        (.day, "2026-03-08T12:00:00-04:00", ["0:00", "6:00", "12:00", "18:00"]),
        (.day, "2026-11-01T12:00:00-05:00", ["0:00", "6:00", "12:00", "18:00"]),
        (.hour, "2026-11-01T23:50:00-05:00", ["23:00", "23:15", "23:30"]),
        (.hour, "2026-03-08T03:30:00-04:00", ["1:30", "1:45", "3:00", "3:15"]),
    ] as [(TimelineSpan, String, [String])])
    func labelsOnClockChange(span: TimelineSpan, now: String, expected: [String]) throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let interval = TimelineWindow(span: span).interval(now: try Date(now, strategy: .iso8601), calendar: newYork)
        let labels = span.labeledTimes(in: interval, calendar: newYork).map { time in
            let parts = newYork.dateComponents([.hour, .minute], from: time)
            return "\(parts.hour!):\(parts.minute! < 10 ? "0" : "")\(parts.minute!)"
        }
        #expect(labels == expected)
    }

    @Test("Earlier stays put when there is nothing earlier")
    func nothingEarlier() {
        var window = TimelineWindow(span: .hour)
        window.goEarlier(in: temporary.history, now: now)
        #expect(window == TimelineWindow(span: .hour))
    }

    @Test("A day is a calendar day, and Earlier goes to the last day with readings")
    func days() throws {
        try temporary.record(at: [midnight - 3 * 86_400 + 5])
        var window = TimelineWindow(span: .day)
        #expect(window.interval(now: now, calendar: utc).start.timeIntervalSince1970 == midnight)
        window.goEarlier(in: temporary.history, now: now, calendar: utc)
        #expect(window.interval(now: now, calendar: utc).start.timeIntervalSince1970 == midnight - 3 * 86_400)
        #expect(!window.isLive)
    }
}

@Suite struct HeartRateGraphTests {
    private func graph(_ samples: [HeartRateSample], duration: Double = 600, target: TargetRange? = nil) -> HeartRateGraph {
        HeartRateGraph(samples: samples, in: DateInterval(start: .init(timeIntervalSince1970: 0), duration: duration), target: target)
    }

    @Test("Joins continuous readings and breaks the line at a pause")
    func stretches() {
        let points = graph([.at(0), .at(2), .at(4), .at(60)]).points
        #expect(points.map(\.stretch) == [1, 1, 1, 2])
        #expect(points.map(\.isAlone) == [false, false, false, true])
    }

    @Test("A long graph averages readings into few points, still joined")
    func averages() {
        let samples = (0..<3_600).map { HeartRateSample.at(Double($0), $0.isMultiple(of: 2) ? 70 : 80) }
        let points = graph(samples, duration: 3_600).points
        #expect(points.count == 300)
        #expect(Set(points.map(\.stretch)) == [1])
        #expect(Set(points.map(\.beatsPerMinute)) == [75])
    }

    @Test("A short spike still shows on a long graph")
    func spike() {
        let samples = (0..<3_600).map { HeartRateSample.at(Double($0), $0 == 1_000 ? 150 : 80) }
        let graph = graph(samples, duration: 3_600)
        #expect(graph.points.map(\.range.upperBound).max() == 150)
        #expect(graph.scale.upperBound >= 150)
    }

    @Test("A point keeps its place as time moves on")
    func stable() {
        let samples = (0..<100).map { HeartRateSample.at(Double($0), 60 + $0) }
        let all = graph(samples).points, later = graph(Array(samples.dropFirst(10))).points
        #expect(later == Array(all.dropFirst(5)))
    }

    @Test("The scale holds every reading and the target, in tens", arguments: [
        ([72], nil, 60...100), ([], nil, 40...120), ([72, 131], nil, 60...140), ([72], TargetRange(low: 90, high: 110), 60...120),
    ] as [([Int], TargetRange?, ClosedRange<Int>)])
    func scale(beats: [Int], target: TargetRange?, expected: ClosedRange<Int>) {
        let samples = beats.enumerated().map { HeartRateSample.at(Double($0.offset * 10), $0.element) }
        #expect(graph(samples, target: target).scale == expected)
    }
}
