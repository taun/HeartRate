import Charts
import HeartRateKit
import SwiftUI

/// The graph of the heart rate over time, and the controls to look further back.
struct TimelineSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage("timeline.span") private var savedSpan = TimelineSpan.tenMinutes
    @State private var window = TimelineWindow(span: .tenMinutes)
    @ScaledMetric(relativeTo: .body) private var chartHeight = 190.0

    var body: some View {
        // The graph moves on as often as it gets a new point.
        TimelineView(.periodic(from: .now, by: window.span.updateInterval)) { context in
            let now = context.date
            let interval = window.interval(now: now)
            let samples = model.history.samples(in: interval)
            VStack(alignment: .leading, spacing: 10) {
                Picker("Time shown", selection: span) {
                    ForEach(TimelineSpan.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)

                Text(title(interval: interval, now: now))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                if let summary = HeartRateSummary(samples) {
                    SummaryRow(summary: summary)
                }
                HeartRateChart(
                    graph: HeartRateGraph(samples: samples, in: interval, target: model.target),
                    interval: interval, span: window.span, target: model.target, isLive: window.isLive(now: now)
                )
                .frame(minHeight: chartHeight, maxHeight: .infinity)
                // The graph's numbers stop growing where they would no longer fit beside each other.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                if model.isHistoryFailing {
                    Label("New heart rates aren’t being saved. This device may be out of storage.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.body)
                }
                navigation(interval: interval, now: now)
            }
        }
        .onAppear { window.span = savedSpan }
    }

    private var span: Binding<TimelineSpan> {
        Binding { window.span } set: {
            window.span = $0
            savedSpan = $0
        }
    }

    private func navigation(interval: DateInterval, now: Date) -> some View {
        let isLive = window.isLive(now: now)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { navigationButtons(interval: interval, isLive: isLive) }
            VStack(spacing: 12) { navigationButtons(interval: interval, isLive: isLive) }
        }
        .font(.title3)
        .buttonStyle(.bordered)
    }

    @ViewBuilder private func navigationButtons(interval: DateInterval, isLive: Bool) -> some View {
        Button { window.goEarlier(in: model.history, now: .now) } label: {
            Label("Earlier", systemImage: "chevron.left").frame(maxWidth: .infinity, minHeight: 32)
        }
        .disabled(model.history.lastSample(before: interval.start) == nil)
        if !isLive {
            Button { window.goToNow() } label: {
                Text("Now").frame(maxWidth: .infinity, minHeight: 32)
            }
            Button { window.goLater(in: model.history, now: .now) } label: {
                HStack {
                    Text("Later")
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 32)
            }
        }
    }

    private func title(interval: DateInterval, now: Date) -> String {
        if window.isLive(now: now) {
            return switch window.span {
            case .tenMinutes: "Last 10 minutes"
            case .hour: "Last hour"
            case .day: "Today"
            }
        }
        let day = if Calendar.current.isDateInToday(interval.start) {
            "Today"
        } else if Calendar.current.isDateInYesterday(interval.start) {
            "Yesterday"
        } else {
            interval.start.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
        if window.span == .day { return day }
        return "\(day), \((interval.start..<interval.end).formatted(date: .omitted, time: .shortened))"
    }
}

private extension TimelineSpan {
    var title: String {
        switch self {
        case .tenMinutes: "10 Min"
        case .hour: "Hour"
        case .day: "Day"
        }
    }

    var updateInterval: TimeInterval {
        switch self {
        case .tenMinutes: 2
        case .hour: 12
        case .day: 60
        }
    }
}

private struct SummaryRow: View {
    let summary: HeartRateSummary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { items }
            VStack(alignment: .leading) { items }
        }
    }

    @ViewBuilder private var items: some View {
        item("Lowest", summary.lowest)
        item("Average", summary.average)
        item("Highest", summary.highest)
    }

    private func item(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.body)
            Text(value, format: .number).font(.title2.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct HeartRateChart: View {
    let graph: HeartRateGraph
    let interval: DateInterval
    let span: TimelineSpan
    let target: TargetRange?
    let isLive: Bool

    var body: some View {
        Chart {
            if let target {
                RectangleMark(
                    xStart: .value("Start", interval.start), xEnd: .value("End", interval.end),
                    yStart: .value("Lowest target", target.low), yEnd: .value("Highest target", target.high)
                )
                .foregroundStyle(Color.targetBand.opacity(0.2))
                .accessibilityHidden(true)
                ForEach([target.low, target.high], id: \.self) { edge in
                    RuleMark(y: .value("Target", edge))
                        .foregroundStyle(Color.targetBand)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 4]))
                        .accessibilityHidden(true)
                }
            }
            ForEach(graph.points) { point in
                if point.isAlone {
                    PointMark(x: .value("Time", point.time), y: .value("Heart rate", point.beatsPerMinute))
                        .foregroundStyle(.red)
                } else {
                    LineMark(
                        x: .value("Time", point.time), y: .value("Heart rate", point.beatsPerMinute),
                        series: .value("Stretch", point.stretch)
                    )
                    .foregroundStyle(.red)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .chartXScale(domain: interval.start...interval.end)
        .chartYScale(domain: graph.scale)
        .chartXAxis {
            AxisMarks(values: span.labeledTimes(in: interval)) { _ in
                AxisGridLine()
                AxisValueLabel(format: timeFormat)
                    .font(.body)
                    .foregroundStyle(Color.primary)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel().font(.body).foregroundStyle(Color.primary)
            }
        }
        .chartLegend(.hidden)
        .overlay {
            if graph.points.isEmpty {
                Text(isLive ? "Your heart rate will appear here." : "No heart rates at this time.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .accessibilityLabel("Heart rate graph")
    }

    /// Short, so that several fit. The title above the graph says whether it is morning or afternoon.
    private var timeFormat: Date.FormatStyle {
        span == .day ? .dateTime.hour() : .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
    }
}
