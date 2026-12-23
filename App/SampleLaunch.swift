#if DEBUG
import Foundation
import HeartRateKit

/// Sample data for checking screens in the Simulator, which has no Bluetooth. Launch a debug build with
/// `-sample <state>`. Nothing is read from or written to the app's own history and settings.
enum SampleLaunch: String {
    case reading, low, high, noTarget, noReading, looking, bluetoothOff, notAllowed, pairing, searching, found, foundTwo

    static func model() -> AppModel? {
        guard let name = UserDefaults.standard.string(forKey: "sample"), let sample = SampleLaunch(rawValue: name) else { return nil }
        return sample.makeModel()
    }

    private func makeModel() -> AppModel? {
        let suite = "sample"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let folder = URL.temporaryDirectory.appending(path: "sample-history")
        try? FileManager.default.removeItem(at: folder)
        guard let defaults = UserDefaults(suiteName: suite), let history = try? HeartRateHistory(directory: folder) else { return nil }

        let monitor = HeartRateMonitor(defaults: defaults)
        let model = AppModel(monitor: monitor, history: history, defaults: defaults)
        if self != .noTarget { model.setTarget(TargetRange(low: 90, high: 110)) }

        let strap = "Polar H10 A1B2C3D4"
        switch self {
        case .pairing: monitor.pretend(.connected)
        case .searching: monitor.pretend(.waiting)
        case .found: monitor.pretend(.waiting, found: [strap])
        case .foundTwo: monitor.pretend(.waiting, found: [strap, "Polar H10 5E6F7A8B"])
        case .bluetoothOff: monitor.pretend(.bluetoothOff, saved: strap)
        case .notAllowed: monitor.pretend(.notAllowed, saved: strap)
        case .looking: monitor.pretend(.waiting, saved: strap)
        case .noReading: monitor.pretend(.connected, saved: strap, battery: 80)
        case .reading, .low, .high, .noTarget: monitor.pretend(.connected, saved: strap, battery: self == .low ? 10 : 80)
        }

        let now = Date.now
        // Two days ago, this morning, and the last 25 minutes with the strap off for a moment.
        for (start, length) in [(-180_000.0, 2_400.0), (-14_000, 1_800), (-1_500, 900), (-540, 540)] {
            for second in stride(from: start, to: start + length, by: 1) {
                try? history.append(HeartRateSample(time: now.addingTimeInterval(second), beatsPerMinute: beats(at: second)))
            }
        }
        if [.reading, .low, .high, .noTarget].contains(self) {
            Task {
                while !Task.isCancelled {
                    let rate = UInt8(clamping: beats(at: Date.now.timeIntervalSince(now)))
                    if let packet = HeartRateMeasurement(packet: Data([0x10, rate])) { model.record(packet, at: .now) }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
        return model
    }

    private func beats(at second: Double) -> Int {
        let middle: Double = switch self {
        case .low: 74
        case .high: 124
        default: 100
        }
        return Int(middle + 9 * sin(second / 97) + 4 * sin(second / 23) + 1.5 * sin(second / 3))
    }
}
#endif
