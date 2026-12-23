import Foundation
import HeartRateKit
import Observation

/// What the app knows: the monitor, the latest heart rate, the target and the history.
@Observable
final class AppModel {
    /// What to tell the person right now.
    enum Status: Equatable {
        case bluetoothOff, notAllowed, unsupported
        /// The monitor isn't connected.
        case lookingForMonitor
        /// The monitor is connected, but has no heart rate: the strap is loose, dry or just put on.
        case noReading
        case reading(beatsPerMinute: Int)
    }

    let monitor: HeartRateMonitor
    @ObservationIgnored let history: HeartRateHistory
    /// Whether the last reading couldn't be written to the history.
    private(set) var isHistoryFailing = false
    /// The target the heart rate is compared with, or `nil` while it is turned off.
    var target: TargetRange? { isTargetOn ? lastTarget : nil }
    /// The target chosen last, kept while it is turned off.
    private(set) var lastTarget: TargetRange?
    private var isTargetOn: Bool

    private var latest: HeartRateSample?
    @ObservationIgnored let defaults: UserDefaults

    /// How long a heart rate stays on screen without a new one. The monitor sends one about every second.
    private static let readingLifetime: TimeInterval = 5
    private static let targetOnKey = "target.on"
    private static let targetLowKey = "target.low"
    private static let targetHighKey = "target.high"

    init(monitor: HeartRateMonitor, history: HeartRateHistory, defaults: UserDefaults) {
        self.monitor = monitor
        self.history = history
        self.defaults = defaults
        isTargetOn = defaults.bool(forKey: Self.targetOnKey)
        if let low = defaults.object(forKey: Self.targetLowKey) as? Int,
           let high = defaults.object(forKey: Self.targetHighKey) as? Int {
            lastTarget = TargetRange(low: low, high: high)
        }
        monitor.onMeasurement = { [weak self] in self?.record($0, at: .now) }
        monitor.onDisconnect = { [weak self] in self?.latest = nil }
    }

    func status(now: Date) -> Status {
        switch monitor.connection {
        case .bluetoothOff: return .bluetoothOff
        case .notAllowed: return .notAllowed
        case .unsupported: return .unsupported
        case .waiting: return .lookingForMonitor
        case .connected:
            guard let latest, abs(now.timeIntervalSince(latest.time)) < Self.readingLifetime else { return .noReading }
            return .reading(beatsPerMinute: latest.beatsPerMinute)
        }
    }

    func setTarget(_ target: TargetRange) {
        lastTarget = target
        isTargetOn = true
        defaults.set(target.low, forKey: Self.targetLowKey)
        defaults.set(target.high, forKey: Self.targetHighKey)
        defaults.set(true, forKey: Self.targetOnKey)
    }

    func turnOffTarget() {
        isTargetOn = false
        defaults.set(false, forKey: Self.targetOnKey)
    }

    func record(_ measurement: HeartRateMeasurement, at time: Date) {
        guard measurement.isUsable else {
            latest = nil
            return
        }
        let sample = HeartRateSample(time: time, beatsPerMinute: measurement.beatsPerMinute)
        latest = sample
        do {
            try history.append(sample)
            if isHistoryFailing { isHistoryFailing = false }
        } catch {
            isHistoryFailing = true
        }
    }
}

extension AppModel {
    /// The model for this launch: the real one, or in a debug build a sample one asked for with a launch argument.
    static func forLaunch() -> AppModel {
        #if DEBUG
        if let sample = SampleLaunch.model() { return sample }
        #endif
        let model = AppModel(monitor: HeartRateMonitor(defaults: .standard), history: openHistory(), defaults: .standard)
        model.monitor.start()
        return model
    }

    private static func openHistory() -> HeartRateHistory {
        do {
            return try HeartRateHistory(directory: .applicationSupportDirectory.appending(path: "HeartRate"))
        } catch {
            // Without its own folder in its own container, the app has nowhere to run at all.
            fatalError("Can't open the heart rate history: \(error)")
        }
    }
}
