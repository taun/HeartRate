import HeartRateKit
import SwiftUI

/// Chooses the lowest and highest heart rate to aim for.
struct TargetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Starts at the current target, then holds the choice until Done.
    @State private var draft: TargetRange
    private let hasTarget: Bool

    init(current: TargetRange?) {
        _draft = State(initialValue: current ?? .suggested)
        hasTarget = current != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("Stay between \(draft.low) and \(draft.high)")
                        .font(.title2.bold())
                    HStack(spacing: 12) {
                        wheel("Lowest", selection: low, values: lowValues)
                        wheel("Highest", selection: high, values: highValues)
                    }
                    Text("Ask your doctor which heart rates are right for you.")
                        .font(.body)
                    if hasTarget {
                        Button("Turn Off Target", role: .destructive) {
                            model.setTarget(nil)
                            dismiss()
                        }
                        .font(.title3)
                        .frame(minHeight: 44)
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
    }

    private var lowValues: ClosedRange<Int> {
        TargetRange.allowed.lowerBound...(TargetRange.allowed.upperBound - TargetRange.minimumWidth)
    }

    /// Only what is above the lowest, so an impossible range can't be chosen.
    private var highValues: ClosedRange<Int> {
        (draft.low + TargetRange.minimumWidth)...TargetRange.allowed.upperBound
    }

    private var low: Binding<Int> {
        Binding { draft.low } set: { draft = TargetRange(low: $0, high: draft.high) }
    }

    private var high: Binding<Int> {
        Binding { draft.high } set: { draft = TargetRange(low: draft.low, high: $0) }
    }

    private func wheel(_ title: String, selection: Binding<Int>, values: ClosedRange<Int>) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.title3.bold())
                .accessibilityHidden(true)
            Picker(title, selection: selection) {
                ForEach(values, id: \.self) { value in
                    Text(value, format: .number).font(.title)
                }
            }
            .pickerStyle(.wheel)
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
