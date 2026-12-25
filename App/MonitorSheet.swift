import SwiftUI

/// The monitor in use, its battery, and the way to change to another.
struct MonitorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isChanging = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Monitor", model.monitor.savedMonitor?.name ?? "None")
                    row("Status", model.monitor.connection == .connected ? "Connected" : "Not connected")
                    if let percent = model.monitor.batteryPercent {
                        row("Battery", "\(percent)%")
                    }
                } footer: {
                    if let percent = model.monitor.batteryPercent, percent <= HeartRateMonitor.lowBatteryPercent {
                        Text("Replace the battery soon. A Polar H10 takes a CR2025 coin battery, not a CR2032.")
                            .font(.body)
                            .foregroundStyle(Color.primary)
                    }
                }
                if model.monitor.connection == .waiting {
                    Section {
                        ConnectionAdvice()
                    } header: {
                        Text("If it doesn’t connect").foregroundStyle(Self.quietText)
                    }
                }
                Section {
                    Button("Use a Different Monitor") { isChanging = true }
                }
                Section {
                    WebLink.help
                    WebLink.privacyPolicy
                } footer: {
                    Text("This app doesn’t send your heart rates to anyone.")
                        .font(.body)
                        .foregroundStyle(Color.primary)
                }
            }
            .font(.title3)
            .navigationTitle("Monitor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $isChanging) {
                PairingView { dismiss() }
                    .navigationTitle("Find a Monitor")
                    .onDisappear { model.monitor.stopSearch() }
            }
        }
    }

    /// Quieter than the main text, but darker than the system's grey, which is hard to read.
    private static let quietText = Color.primary.opacity(0.7)

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value).foregroundStyle(Self.quietText)
        }
    }
}
