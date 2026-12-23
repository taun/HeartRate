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
                } else if monitor.found.isEmpty {
                    searching
                } else {
                    results
                }
            }
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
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
            if isTakingLong {
                SearchAdvice()
            }
        }
    }

    private var results: some View {
        VStack(spacing: 20) {
            Text(monitor.found.count == 1 ? "Found your monitor" : "Choose your monitor")
                .font(.title.bold())
            ForEach(monitor.found) { found in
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
            }
            if monitor.found.count > 1 {
                Text("The letters and numbers after the name are also printed on the monitor.")
                    .font(.body)
            }
        }
        .multilineTextAlignment(.center)
    }
}

/// What to try when the monitor can't be found.
struct SearchAdvice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Things to try")
                .font(.headline)
            Label("Wet the back of the strap. It only turns on against damp skin.", systemImage: "drop.fill")
            Label("Press the monitor firmly onto the strap until both sides click.", systemImage: "hand.point.up.left.fill")
            Label("Close other heart rate apps, such as Polar Beat.", systemImage: "xmark.app.fill")
        }
        .font(.title3)
        .frame(maxWidth: .infinity, alignment: .leading)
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
        case .notAllowed: "The app needs Bluetooth to hear your monitor. Open Settings and turn on Bluetooth for Heart Rate."
        case .unsupported: "This device can’t connect to a heart rate monitor."
        }
    }
}
