import HeartRateKit
import SwiftUI

/// Chooses the lowest and highest heart rate to aim for.
struct TargetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Starts at `initial`, then holds the choice until Done.
    @State private var choice: TargetChoice
    private let initial: TargetRange

    init(initial: TargetRange) {
        self.initial = initial
        _choice = State(initialValue: TargetChoice(initial))
    }

    private var draft: TargetRange { choice.range }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("Stay between \(draft.low) and \(draft.high)")
                        .font(.title2.bold())
                    HStack(spacing: dynamicTypeSize.isAccessibilitySize ? 32 : 12) {
                        wheel("Lowest", selection: low, values: lowValues)
                        wheel("Highest", selection: high, values: highValues)
                    }
                    Text("Ask your doctor which heart rates are right for you.")
                        .font(.body)
                    if model.target != nil {
                        Button {
                            model.turnOffTarget()
                            dismiss()
                        } label: {
                            Text("Turn Off Target")
                                .font(.title3)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(.rect)
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Target")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        model.setTarget(draft)
                        dismiss()
                    }
                }
            }
        }
        // A swipe would lose the new numbers without a word. Cancel and Done stay in sight.
        .interactiveDismissDisabled(draft != initial)
    }

    private var lowValues: ClosedRange<Int> {
        TargetRange.allowed.lowerBound...(TargetRange.allowed.upperBound - TargetRange.minimumWidth)
    }

    /// Only what is above the lowest, so an impossible range can't be chosen.
    private var highValues: ClosedRange<Int> {
        (draft.low + TargetRange.minimumWidth)...TargetRange.allowed.upperBound
    }

    private var low: Binding<Int> {
        Binding { draft.low } set: { choice.setLow($0) }
    }

    private var high: Binding<Int> {
        Binding { draft.high } set: { choice.setHigh($0) }
    }

    private func wheel(_ title: String, selection: Binding<Int>, values: ClosedRange<Int>) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.title3.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityHidden(true)
            Picker(title, selection: selection) {
                ForEach(values, id: \.self) { value in
                    Text(value, format: .number).font(.title)
                }
            }
            .pickerStyle(.wheel)
            // A wheel's rows don't grow, so larger numbers would overlap. The choice is also written above, at any size.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            // A wheel's own accessibility element has no name and gives the row's number, not the heart rate.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue("\(selection.wrappedValue) beats per minute")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment where selection.wrappedValue < values.upperBound: selection.wrappedValue += 1
                case .decrement where selection.wrappedValue > values.lowerBound: selection.wrappedValue -= 1
                default: break
                }
            }
        }
    }
}
