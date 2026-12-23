import Foundation

/// Every heart rate recorded on this device, kept in one small file per day.
///
/// A file is a run of 6-byte records: the time in whole seconds since 1970 (`UInt32`), then the beats per minute
/// (`UInt16`), both little-endian. Files are only ever added to, so a crash can lose at most the last reading.
/// Days are UTC days, which don't move when the person travels; callers ask by time and never see them.
public final class HeartRateHistory {
    private static let recordSize = 6
    private static let secondsPerDay = 86_400

    private let directory: URL
    private var loadedDays: [Int: [HeartRateSample]] = [:]
    /// The days that have a file, in order.
    private var days: [Int]
    private var openFile: (day: Int, handle: FileHandle)?

    /// Opens the history in `directory`, which is made if it isn't there.
    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        days = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "heartrate" }
            .compactMap { Int($0.deletingPathExtension().lastPathComponent) }
            .sorted()
    }

    /// Records a sample. It is kept in memory even when writing it to the file throws.
    public func append(_ sample: HeartRateSample) throws {
        let seconds = UInt32(clamping: Int(sample.time.timeIntervalSince1970))
        let beats = UInt16(clamping: sample.beatsPerMinute)
        let stored = Self.sample(seconds: seconds, beats: beats)
        let day = Int(seconds) / Self.secondsPerDay

        var samples = samples(onDay: day)
        // The clock can be set back; keep the samples in time order, which the searches rely on.
        samples.insert(stored, at: samples.partitioningIndex { $0.time > stored.time })
        loadedDays[day] = samples
        if !days.contains(day) {
            days.insert(day, at: days.partitioningIndex { $0 > day })
        }

        try write(seconds: seconds, beats: beats, day: day)
    }

    /// The samples from the interval's start up to, but not including, its end.
    public func samples(in interval: DateInterval) -> [HeartRateSample] {
        let first = Self.day(of: interval.start), last = Self.day(of: interval.end)
        return days.filter { (first...last).contains($0) }.flatMap { day in
            let samples = samples(onDay: day)
            let start = samples.partitioningIndex { $0.time >= interval.start }
            let end = samples.partitioningIndex { $0.time >= interval.end }
            return samples[start..<end]
        }
    }

    public func lastSample(before time: Date) -> HeartRateSample? {
        for day in days.reversed() where day <= Self.day(of: time) {
            let samples = samples(onDay: day)
            let end = samples.partitioningIndex { $0.time >= time }
            if end > 0 { return samples[end - 1] }
        }
        return nil
    }

    public func firstSample(atOrAfter time: Date) -> HeartRateSample? {
        for day in days where day >= Self.day(of: time) {
            let samples = samples(onDay: day)
            let start = samples.partitioningIndex { $0.time >= time }
            if start < samples.count { return samples[start] }
        }
        return nil
    }

    // MARK: - Files

    private static func day(of time: Date) -> Int {
        Int((time.timeIntervalSince1970 / Double(secondsPerDay)).rounded(.down))
    }

    private static func sample(seconds: UInt32, beats: UInt16) -> HeartRateSample {
        HeartRateSample(time: Date(timeIntervalSince1970: Double(seconds)), beatsPerMinute: Int(beats))
    }

    private func file(forDay day: Int) -> URL {
        directory.appending(path: "\(day).heartrate")
    }

    private func samples(onDay day: Int) -> [HeartRateSample] {
        if let loaded = loadedDays[day] { return loaded }
        guard days.contains(day), let data = try? Data(contentsOf: file(forDay: day)) else { return [] }
        let bytes = [UInt8](data)
        let samples = stride(from: 0, through: bytes.count - Self.recordSize, by: Self.recordSize).map { start in
            let seconds = (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[start + $1]) << (8 * $1) }
            let beats = UInt16(bytes[start + 4]) | UInt16(bytes[start + 5]) << 8
            return Self.sample(seconds: seconds, beats: beats)
        }
        .sorted { $0.time < $1.time }
        loadedDays[day] = samples
        return samples
    }

    private func write(seconds: UInt32, beats: UInt16, day: Int) throws {
        let record = (0..<4).map { UInt8(truncatingIfNeeded: seconds >> (8 * $0)) }
            + (0..<2).map { UInt8(truncatingIfNeeded: beats >> (8 * $0)) }
        do {
            try handle(forDay: day).write(contentsOf: Data(record))
        } catch {
            // Part of the record may have been written: opening the file again cuts it off.
            try? openFile?.handle.close()
            openFile = nil
            throw error
        }
    }

    private func handle(forDay day: Int) throws -> FileHandle {
        if let openFile, openFile.day == day { return openFile.handle }
        try openFile?.handle.close()
        openFile = nil

        let url = file(forDay: day)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try Data().write(to: url)
        }
        let handle = try FileHandle(forWritingTo: url)
        let length = try handle.seekToEnd()
        let wholeRecords = length - length % UInt64(Self.recordSize)
        if wholeRecords != length {
            try handle.truncate(atOffset: wholeRecords)
        }
        openFile = (day, handle)
        return handle
    }
}

extension RandomAccessCollection {
    /// The first index whose element satisfies `predicate`, given that every element after it does too.
    func partitioningIndex(where predicate: (Element) -> Bool) -> Index {
        var low = startIndex, length = count
        while length > 0 {
            let half = length / 2
            let middle = index(low, offsetBy: half)
            if predicate(self[middle]) {
                length = half
            } else {
                low = index(after: middle)
                length -= half + 1
            }
        }
        return low
    }
}
