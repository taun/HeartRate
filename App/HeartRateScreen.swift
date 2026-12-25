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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var sheet: Sheet?

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                layout(isWide: isWide(screen.size))
                    .padding()
                    .frame(maxWidth: isWide(screen.size) ? 1_400 : 1_000, minHeight: screen.size.height)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .target: TargetSheet(initial: model.lastTarget ?? .suggested)
            case .monitor: MonitorSheet()
            }
        }
    }

    /// Whether the window is an iPad's on its side: too short for the large number above the graph, but with room for
    /// it beside the graph.
    private func isWide(_ size: CGSize) -> Bool {
        verticalSizeClass == .regular && size.width >= 900 && size.width > size.height
    }

    /// Wider for the largest text, which would otherwise shrink to fit.
    private var wideColumn: CGFloat { dynamicTypeSize.isAccessibilitySize ? 520 : 400 }

    private func layout(isWide: Bool) -> some View {
        // One layout that changes, not two, so that turning the device keeps the time being looked at.
        let isShort = verticalSizeClass == .compact
        // With the largest text the graph's side can be taller than the screen, and centering would push the heart rate down.
        let isCentered = isWide && !dynamicTypeSize.isAccessibilitySize
        let layout = isShort || isWide
            ? AnyLayout(HStackLayout(alignment: isCentered ? .center : .top, spacing: isWide ? 32 : 24))
            : AnyLayout(VStackLayout(spacing: 16))
        return layout {
            VStack(spacing: 14) {
                MonitorButton { sheet = .monitor }
                CurrentHeartRate { sheet = .monitor }
                TargetButton { sheet = .target }
            }
            .frame(maxWidth: isWide ? wideColumn : isShort ? 300 : nil)
            TimelineSection()
        }
    }
}

/// The monitor's name and whether it is connected; opens the monitor's sheet.
struct MonitorButton: View {
    @Environment(AppModel.self) private var model
    let action: () -> Void

    var body: some View {
        let monitor = model.monitor
        let isConnected = monitor.connection == .connected
        let isBatteryLow = (monitor.batteryPercent ?? 100) <= HeartRateMonitor.lowBatteryPercent
        Button(action: action) {
            VStack(spacing: 2) {
                Label(isConnected ? "Monitor connected" : "Monitor not connected",
                      systemImage: Self.symbol(isConnected: isConnected))
                if isBatteryLow, let percent = monitor.batteryPercent {
                    Label("Monitor battery low: \(percent)%", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.primary)
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityHint("Shows your monitor")
    }

    static func symbol(isConnected: Bool) -> String {
        isConnected ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right.slash"
    }
}

/// The big number, or why there isn't one.
private struct CurrentHeartRate: View {
    @Environment(AppModel.self) private var model
    /// Opens the monitor's sheet, which says what to try.
    let onTrouble: () -> Void

    var body: some View {
        // The clock is what notices that the readings have stopped.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            CurrentHeartRateContent(status: model.status(now: context.date), target: model.target, onTrouble: onTrouble)
        }
    }
}

private struct CurrentHeartRateContent: View {
    let status: AppModel.Status
    let target: TargetRange?
    let onTrouble: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            switch status {
            case .reading(let beats):
                Reading(beatsPerMinute: beats, targetStatus: target?.status(of: beats))
            case .noReading:
                message("Waiting for your heartbeat…", "Check that the strap is damp and snug against your skin.")
            case .lookingForMonitor:
                message("Put on your chest strap", "Your heart rate appears here by itself.")
                Button(action: onTrouble) {
                    Text("Trouble Connecting?")
                        .font(.title3)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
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
        .onChange(of: announcement) { _, announcement in
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    private var isReading: Bool {
        if case .reading = status { true } else { false }
    }

    /// What VoiceOver says when the screen changes by itself. It stays the same from one reading to the next.
    private var announcement: String {
        switch status {
        case .reading: "Your heart rate is showing"
        case .noReading: "Waiting for your heartbeat"
        case .lookingForMonitor: "Monitor not connected"
        case .bluetoothOff: "Bluetooth is off"
        case .notAllowed: "Bluetooth isn’t allowed"
        case .unsupported: "No Bluetooth here"
        }
    }

    private func message(_ title: String, _ advice: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.title.bold())
            Text(advice).font(.title3)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 16)
        .accessibilityElement(children: .combine)
    }
}

/// The heart rate and where it is against the target, large enough to read from a distance, and larger on an iPad.
private struct Reading: View {
    let beatsPerMinute: Int
    let targetStatus: TargetStatus?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0

    var body: some View {
        let isLarge = horizontalSizeClass == .regular && verticalSizeClass == .regular
        VStack(spacing: 6) {
            Text(beatsPerMinute, format: .number)
                .font(.system(size: (isLarge ? 190 : 100) * scale, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text("beats per minute")
                .font(isLarge ? .title : .title3)
            if let targetStatus {
                Label(targetStatus.text, systemImage: targetStatus.symbol)
                    .font(.system(size: (isLarge ? 60 : 36) * scale, weight: .bold))
                    .foregroundStyle(targetStatus.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A word, a symbol and a color, so that none of them carries the meaning alone.
private extension TargetStatus {
    var text: String {
        switch self {
        case .below: "Below target"
        case .within: "On target"
        case .above: "Above target"
        }
    }

    var symbol: String {
        switch self {
        case .below: "arrow.down"
        case .within: "checkmark"
        case .above: "arrow.up"
        }
    }

    var color: Color {
        switch self {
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
