import HeartRateKit
import SwiftUI

/// The app's one main screen: the heart rate now, the target, and the graph over time.
struct HeartRateScreen: View {
    private enum Sheet: Identifiable {
        case target, monitor
        var id: Self { self }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var sheet: Sheet?

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                layout
                    .padding()
                    .frame(maxWidth: 1_000, minHeight: screen.size.height)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .target: TargetSheet(current: model.target)
            case .monitor: MonitorSheet()
            }
        }
    }

    @ViewBuilder private var layout: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .top, spacing: 24) {
                now.frame(maxWidth: 300)
                TimelineSection()
            }
        } else {
            VStack(spacing: 16) {
                now
                TimelineSection()
            }
        }
    }

    private var now: some View {
        VStack(spacing: 10) {
            MonitorButton { sheet = .monitor }
            CurrentHeartRate()
            TargetButton { sheet = .target }
        }
    }
}

/// The monitor's name and whether it is connected; opens the monitor's sheet.
private struct MonitorButton: View {
    @Environment(AppModel.self) private var model
    let action: () -> Void

    var body: some View {
        let monitor = model.monitor
        let isConnected = monitor.connection == .connected
        let isBatteryLow = (monitor.batteryPercent ?? 100) <= 20
        Button(action: action) {
            VStack(spacing: 2) {
                Label(isConnected ? "Monitor connected" : "Monitor not connected",
                      systemImage: isConnected ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right.slash")
                if isBatteryLow, let percent = monitor.batteryPercent {
                    Label("Monitor battery low: \(percent)%", systemImage: "battery.25percent")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityHint("Shows your monitor")
    }
}

/// The big number, or why there isn't one.
private struct CurrentHeartRate: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // The clock is what notices that the readings have stopped.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            CurrentHeartRateContent(status: model.status(now: context.date), target: model.target)
        }
    }
}

private struct CurrentHeartRateContent: View {
    let status: AppModel.Status
    let target: TargetRange?
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 104.0
    @State private var isTakingLong = false

    var body: some View {
        VStack(spacing: 10) {
            switch status {
            case .reading(let beats): reading(beats)
            case .noReading:
                message("Waiting for your heartbeat…", "Check that the strap is damp and snug against your skin.")
            case .lookingForMonitor:
                message("Looking for your monitor…", "Put on your chest strap. It connects by itself.")
                if isTakingLong { SearchAdvice() }
            case .bluetoothOff: BluetoothProblemView(problem: .off)
            case .notAllowed: BluetoothProblemView(problem: .notAllowed)
            case .unsupported: BluetoothProblemView(problem: .unsupported)
            }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: isReading, initial: true) { _, isReading in
            // He watches it from a distance while exercising, so the screen stays on while there is a heart rate.
            UIApplication.shared.isIdleTimerDisabled = isReading
        }
        .task(id: status == .lookingForMonitor) {
            isTakingLong = false
            guard status == .lookingForMonitor, (try? await Task.sleep(for: .seconds(20))) != nil else { return }
            isTakingLong = true
        }
    }

    private var isReading: Bool {
        if case .reading = status { true } else { false }
    }

    private func reading(_ beats: Int) -> some View {
        VStack(spacing: 10) {
            VStack(spacing: 0) {
                Text(beats, format: .number)
                    .font(.system(size: numberSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Text("beats per minute")
                    .font(.title3)
            }
            if let target {
                TargetStatusLabel(status: target.status(of: beats))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func message(_ title: String, _ advice: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.title.bold())
            Text(advice).font(.title3)
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 24)
        .accessibilityElement(children: .combine)
    }
}

/// Where the heart rate is against the target: a word, a symbol and a color, so none of them carries it alone.
private struct TargetStatusLabel: View {
    let status: TargetStatus

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.title2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(color, in: .capsule)
    }

    private var text: String {
        switch status {
        case .below: "Below target"
        case .within: "On target"
        case .above: "Above target"
        }
    }

    private var symbol: String {
        switch status {
        case .below: "arrow.down"
        case .within: "checkmark"
        case .above: "arrow.up"
        }
    }

    private var color: Color {
        switch status {
        case .below: .belowTarget
        case .within: .onTarget
        case .above: .aboveTarget
        }
    }
}

private struct TargetButton: View {
    @Environment(AppModel.self) private var model
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "target")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.bordered)
        .accessibilityHint(model.target == nil ? "" : "Changes your target")
    }

    private var title: String {
        model.target.map { "Target: \($0.low) to \($0.high)" } ?? "Set a Target"
    }
}
