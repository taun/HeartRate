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
        #expect(window.isLive(now: now))
        #expect(window.interval(now: now).end == now)
        #expect(window.interval(now: now).duration == 600)
    }

    @Test("Earlier steps one graph back while the readings go on")
    func stepsBack() throws {
        try temporary.record(at: stride(from: midnight + 48_000, to: midnight + 50_000, by: 10))
        var window = TimelineWindow(span: .tenMinutes)
        window.goEarlier(in: temporary.history, now: now)
        #expect(window.interval(now: now).end == now.addingTimeInterval(-600))
        window.goLater(in: temporary.history, now: now)
        #expect(window.isLive(now: now))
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
        #expect(window.isLive(now: now))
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
        #expect(!window.isLive(now: now, calendar: utc))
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
