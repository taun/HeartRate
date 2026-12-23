import SwiftUI

@main
struct HeartRateApp: App {
    @State private var model = AppModel.forLaunch()

    init() {
        // A segmented control's own text is small and ignores the person's text size.
        UISegmentedControl.appearance().setTitleTextAttributes(
            [.font: UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold), maximumPointSize: 24)],
            for: .normal
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
    }
}

/// The search for a monitor until there is one, then the heart rate.
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.monitor.hasSavedMonitor {
            HeartRateScreen()
        } else {
            NavigationStack {
                PairingView()
                    .navigationTitle("Heart Rate")
            }
        }
    }
}
