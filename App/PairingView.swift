import HeartRateKit
import SwiftUI

/// Finds the monitor and connects to it: the first thing a new person does, and later how to change monitors.
struct PairingView: View {
    @Environment(AppModel.self) private var model
    /// Called once a monitor is chosen.
    var onChoose: () -> Void = {}

    /// Whether the search has gone on long enough to need advice.
    @State private var isTakingLong = false

    private var monitor: HeartRateMonitor { model.monitor }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)

                if !monitor.isSearching {
                    start
                } else if let problem = BluetoothProblem(monitor.connection) {
                    BluetoothProblemView(problem: problem)
                } else if isSavedMonitorConnected {
                    alreadyConnected
                    if !newMonitors.isEmpty { results }
                    stillLooking
                } else if newMonitors.isEmpty {
                    searching
                } else {
                    results
                    stillLooking
                }
            }
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: newMonitors.count) { old, new in
            if new > old { AccessibilityNotification.Announcement("Found a monitor").post() }
        }
        .onChange(of: isSavedMonitorConnected) { _, isConnected in
            if isConnected { AccessibilityNotification.Announcement("Your monitor is connected").post() }
        }
        .task(id: monitor.isSearching) {
            isTakingLong = false
            guard monitor.isSearching, (try? await Task.sleep(for: .seconds(12))) != nil else { return }
            isTakingLong = true
        }
    }

    private var start: some View {
        VStack(spacing: 28) {
            Text("Put on your chest strap")
                .font(.title.bold())
            Text("Wet the back of the strap first, and wear it snugly just below your chest.")
                .font(.title3)
            Button {
                monitor.search()
            } label: {
                Text("Find My Monitor")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.buttonFill)
            if !monitor.hasSavedMonitor {
                VStack(spacing: 4) {
                    Text("This app doesn’t send your heart rates to anyone.")
                    WebLink.privacyPolicy
                        .buttonStyle(TallLinkStyle())
                }
                .font(.body)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var searching: some View {
        VStack(spacing: 24) {
            ProgressView()
                .controlSize(.large)
            Text("Looking for your monitor…")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            if isTakingLong { advice }
        }
    }

    private var results: some View {
        VStack(spacing: 20) {
            Text(newMonitors.count == 1 ? "Found a monitor" : "Choose your monitor")
                .font(.title.bold())
            ForEach(newMonitors) { found in
                Button {
                    monitor.choose(found)
                    onChoose()
                } label: {
                    VStack(spacing: 4) {
                        Text("Connect")
                            .font(.title2.bold())
                        Text(found.name)
                            .font(.title3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent)
                .tint(.buttonFill)
            }
            Text("Check that the letters and numbers match the ones printed on your monitor.")
                .font(.title3)
        }
        .multilineTextAlignment(.center)
    }

    private var stillLooking: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Still looking for others…")
                .font(.body)
        }
        .accessibilityElement(children: .combine)
    }

    /// The monitor in use, which can connect while he is looking for another.
    private var alreadyConnected: some View {
        VStack(spacing: 12) {
            Label("Your monitor is connected", systemImage: "checkmark.circle.fill")
                .font(.title2.bold())
            Text(monitor.savedMonitor?.name ?? "")
                .font(.title3)
            Button {
                monitor.stopSearch()
                onChoose()
            } label: {
                Text("Keep Using It")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .multilineTextAlignment(.center)
    }

    private var isSavedMonitorConnected: Bool {
        monitor.hasSavedMonitor && monitor.connection == .connected
    }

    private var advice: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Things to try")
                .font(.headline)
            ConnectionAdvice()
            WebLink.help
                .buttonStyle(TallLinkStyle())
        }
        .font(.title3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The monitors found, without the one already in use.
    private var newMonitors: [HeartRateMonitor.FoundMonitor] {
        monitor.found.filter { $0.id != monitor.savedMonitor?.id }
    }
}

/// A link standing alone, with enough height to tap. In a list, the row gives it that.
struct TallLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.tint)
            .opacity(configuration.isPressed ? 0.4 : 1)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

/// The app's pages on the web (`docs/`), which open in the browser.
enum WebLink {
    /// The App Store requires a link to this in the app.
    static var privacyPolicy: some View {
        Link("Privacy Policy", destination: URL(string: "https://www.taun.org/HeartRate/privacy.html")!)
    }

    static var help: some View {
        Link("More Help", destination: URL(string: "https://www.taun.org/HeartRate/")!)
    }
}

/// What to try when the monitor doesn't connect.
struct ConnectionAdvice: View {
    var body: some View {
        Label("Wet the back of the strap. The monitor only turns on against damp skin.", systemImage: "drop.fill")
        Label("Press the monitor firmly onto the strap until both sides click.", systemImage: "hand.point.up.left.fill")
        Label("Close other heart rate apps, such as Polar Beat.", systemImage: "xmark.app.fill")
        Label("Try a new battery in the monitor.", systemImage: "battery.25percent")
    }
}

enum BluetoothProblem {
    case off, notAllowed, unsupported

    init?(_ connection: HeartRateMonitor.Connection) {
        switch connection {
        case .bluetoothOff: self = .off
        case .notAllowed: self = .notAllowed
        case .unsupported: self = .unsupported
        case .waiting, .connected: return nil
        }
    }
}

/// Says why Bluetooth isn't working, and offers the fix where the app can.
struct BluetoothProblemView: View {
    let problem: BluetoothProblem
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.title.bold())
            Text(advice)
                .font(.title3)
            if problem == .notAllowed, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button {
                    openURL(settings)
                } label: {
                    Text("Open Settings")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.buttonFill)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var title: String {
        switch problem {
        case .off: "Bluetooth is off"
        case .notAllowed: "Bluetooth isn’t allowed"
        case .unsupported: "No Bluetooth here"
        }
    }

    private var advice: String {
        switch problem {
        case .off: "Open the Settings app, tap Bluetooth, and turn it on."
        case .notAllowed: "The app needs Bluetooth to hear your monitor. Open Settings and turn on Bluetooth for Just Heart Rate."
        case .unsupported: "This device can’t connect to a heart rate monitor."
        }
    }
}
