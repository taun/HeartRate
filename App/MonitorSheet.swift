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
                    LabeledContent("Monitor", value: model.monitor.savedMonitor?.name ?? "None")
                    LabeledContent("Status", value: model.monitor.connection == .connected ? "Connected" : "Not connected")
                    if let percent = model.monitor.batteryPercent {
                        LabeledContent("Battery", value: "\(percent)%")
                    }
                }
                Section {
                    Button("Use a Different Monitor") { isChanging = true }
                } footer: {
                    Text("This app doesn’t send your heart rates to anyone.")
                        .font(.body)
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
}
