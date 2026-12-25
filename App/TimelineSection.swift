import Charts
import HeartRateKit
import SwiftUI

/// The graph of the heart rate over time, and the controls to look further back.
struct TimelineSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage("timeline.span") private var savedSpan = TimelineSpan.tenMinutes
    @State private var window = TimelineWindow(span: .tenMinutes)
    @ScaledMetric(relativeTo: .body) private var chartHeight = 180.0

    var body: some View {
        // Often enough for the newest readings to show soon, and no more, because drawing uses the battery.
        TimelineView(.periodic(from: .now, by: window.span.updateInterval)) { context in
            let now = context.date
            let interval = window.interval(now: now)
            let samples = model.history.samples(in: interval)
            let visible = window.span.visibleInterval(of: interval, samples: samples)
            let title = title(interval: interval)
            let summary = HeartRateSummary(samples)
            VStack(alignment: .leading, spacing: 10) {
                Picker("Time shown", selection: span) {
                    ForEach(TimelineSpan.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)

                ViewThatFits(in: .horizontal) {
                    HStack {
                        heading(title)
                        Spacer()
                        if model.target != nil { TargetKey() }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        heading(title)
                        if model.target != nil { TargetKey() }
                    }
                }
                if let summary {
                    SummaryRow(summary: summary)
                }
                HeartRateChart(
                    graph: HeartRateGraph(samples: samples, in: visible, target: model.target),
                    interval: visible, span: window.span, target: model.target, isLive: window.isLive
                )
                .accessibilityLabel(title)
                .accessibilityValue(spoken(summary))
                .frame(minHeight: chartHeight, maxHeight: .infinity)
                // The graph's numbers stop growing where they would no longer fit beside each other.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                if model.isHistoryFailing {
                    Label("New heart rates aren’t being saved. This device may be out of storage.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.body)
                }
                navigation(interval: interval)
            }
        }
        .onAppear { window.show(savedSpan, in: model.history, now: .now) }
    }

    private var span: Binding<TimelineSpan> {
        Binding { window.span } set: {
            window.show($0, in: model.history, now: .now)
            savedSpan = $0
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private func navigation(interval: DateInterval) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { navigationButtons(interval: interval) }
            VStack(spacing: 12) { navigationButtons(interval: interval) }
        }
        .font(.title3)
        .buttonStyle(.bordered)
    }

    @ViewBuilder private func navigationButtons(interval: DateInterval) -> some View {
        let hasEarlier = model.history.lastSample(before: interval.start) != nil
        // On the first day there is nothing to go back to. Later, the button keeps its place so the others don't move.
        if hasEarlier || !window.isLive {
            Button { window.goEarlier(in: model.history, now: .now) } label: {
                Label("Earlier", systemImage: "chevron.left").frame(maxWidth: .infinity, minHeight: 32)
            }
            .disabled(!hasEarlier)
        }
        if !window.isLive {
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

    private func title(interval: DateInterval) -> String {
        if window.isLive {
            return switch window.span {
            case .tenMinutes: "Heart rate, last 10 minutes"
            case .hour: "Heart rate, last hour"
            case .day: "Heart rate today"
            }
        }
        let day = if Calendar.current.isDateInToday(interval.start) {
            "Today"
        } else if Calendar.current.isDateInYesterday(interval.start) {
            "Yesterday"
        } else {
            interval.start.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(.forDates))
        }
        if window.span == .day { return "Heart rate, \(day)" }
        return "\(day), \((interval.start..<interval.end).formatted(date: .omitted, time: .shortened))"
    }

    private func spoken(_ summary: HeartRateSummary?) -> String {
        guard let summary else { return "No heart rates" }
        let rates = "Lowest \(summary.lowest), average \(summary.average), highest \(summary.highest)."
        return model.target.map { "\(rates) Target \($0.low) to \($0.high)." } ?? rates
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

/// Says what the band across the graph is.
private struct TargetKey: View {
    @ScaledMetric private var size = 18.0

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.targetBand.opacity(0.2))
                .strokeBorder(Color.targetBand, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .frame(width: size, height: size)
            Text("Target").font(.body)
        }
        // The graph's own description gives the target.
        .accessibilityHidden(true)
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
                    RuleMark(
                        x: .value("Time", point.time),
                        yStart: .value("Lowest", point.range.lowerBound), yEnd: .value("Highest", point.range.upperBound)
                    )
                    .foregroundStyle(Color.primary.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 4))
                    .accessibilityHidden(true)
                    PointMark(x: .value("Time", point.time), y: .value("Heart rate", point.beatsPerMinute))
                        .foregroundStyle(Color.primary)
                } else {
                    // The lowest to the highest reading behind each point, which the average alone would hide.
                    AreaMark(
                        x: .value("Time", point.time),
                        yStart: .value("Lowest", point.range.lowerBound), yEnd: .value("Highest", point.range.upperBound),
                        series: .value("Stretch", point.stretch)
                    )
                    .foregroundStyle(Color.primary.opacity(0.3))
                    .accessibilityHidden(true)
                    LineMark(
                        x: .value("Time", point.time), y: .value("Heart rate", point.beatsPerMinute),
                        series: .value("Stretch", point.stretch)
                    )
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .chartXScale(domain: interval.start...interval.end)
        .chartYScale(domain: graph.scale)
        .chartXAxis {
            AxisMarks(values: span.labeledTimes(in: interval)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let time = value.as(Date.self) {
                        Text(verbatim: time.formatted(timeFormat.locale(.forDates)))
                            .font(.body)
                            .foregroundStyle(Color.primary)
                    }
                }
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
    }

    /// Short, so that several fit. AM and PM are left out where the title gives them or the time is the present.
    private var timeFormat: Date.FormatStyle {
        span == .day ? .dateTime.hour() : .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
    }
}

private extension Locale {
    /// The person's locale, for writing dates and times. Where the language and the region differ, such as Canadian English
    /// in the United States, iOS 27.2 writes times with `Locale.current` as nothing at all; the same locale made anew works.
    static var forDates: Locale {
        var components = Locale.Components(locale: .current)
        components.hourCycle = Locale.current.hourCycle
        return Locale(components: components)
    }
}
