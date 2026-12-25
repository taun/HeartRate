import SwiftUI

@main
struct HeartRateApp: App {
    /// Made as soon as the app starts, even when iOS starts it in the background because the monitor came back.
    private let model = AppModel.forLaunch()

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
                // Darker than the system's blue, which is hard to read on a button's grey.
                .tint(.buttonText)
                .defaultAppStorage(model.defaults)
        }
    }
}

/// The search for a monitor until there is one, then the heart rate.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if model.monitor.hasSavedMonitor {
            HeartRateScreen()
        } else {
            NavigationStack {
                PairingView()
                    .navigationTitle("Just Heart Rate")
                    // A large title is one line, which the largest text would cut off.
                    .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
            }
        }
    }
}
