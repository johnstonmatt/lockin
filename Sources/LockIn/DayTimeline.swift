import SwiftUI
import Charts
import LockInCore

/// What a session's timeline covers, in a line: "Tue 20:38 – Wed 05:49 · 8h of 8h".
enum SessionTimeline {
    static func summary(_ session: WorkLog, now: Date) -> String {
        let style = Date.FormatStyle().weekday(.abbreviated).hour().minute()
        let span = "\(session.startedAt.formatted(style)) – \(session.endedAt?.formatted(style) ?? "now")"
        return "\(span) · \(WorkStats.format(session.worked(at: now))) of \(WorkStats.format(session.targetSeconds))"
    }
}

struct DayTimeline: View {
    let intervals: [WorkInterval]
    /// Drawn as ticks over the bar, and listed with the pauses below it.
    var events: [SessionEvent] = []
    let now: Date
    @State private var hovered: WorkInterval.ID?
    @State private var hoveredEvent: SessionEvent.ID?
    /// How close, in points, the pointer must be to a tick to show its event rather than the interval under it.
    private static let tickReach: CGFloat = 5
    var body: some View {
        let totals = PhaseTotals(intervals, at: now)
        VStack(alignment: .leading, spacing: 14) {
            if intervals.isEmpty {
                Text("No time recorded.").foregroundStyle(.secondary).frame(height: 60)
            } else {
                chart
            }
            HStack(spacing: 18) {
                // Overtime is listed only on days that had some.
                ForEach(WorkPhase.allCases.filter { $0 != .overtime || totals[$0] > 0 }, id: \.self) { phase in
                    HistoryLegendKey(label: "\(phase.label) · \(WorkStats.format(totals[phase]))") { HistorySwatch(color: phase.color) }
                }
            }.font(.caption)
            let pauses = intervals.filter { $0.kind == .pause }
            if !pauses.isEmpty || !events.isEmpty {
                // Pauses and events together, in time order: both say what happened when.
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(notes, id: \.id) { note in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(note.at, format: .dateTime.hour().minute()).monospacedDigit().foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                            Group {
                                if let duration = note.duration { Text(WorkStats.format(duration)) }
                                else { Image(systemName: "flag.fill").foregroundStyle(Self.eventColor).accessibilityLabel("Event") }
                            }.monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                            Text(note.text)
                        }
                    }
                }.font(.caption)
            }
        }
    }
    static let eventColor = Color.primary.opacity(0.75)
    /// A pause (with its length) or an event, for the list under the timeline.
    private struct Note { let id: UUID; let at: Date; let duration: Double?; let text: String }
    private var notes: [Note] {
        let pauses = intervals.filter { $0.kind == .pause }
            .map { Note(id: $0.id, at: $0.start, duration: $0.seconds(at: now), text: $0.reason ?? "No reason recorded") }
        return (pauses + events.map { Note(id: $0.id, at: $0.at, duration: nil, text: $0.text) }).sorted { $0.at < $1.at }
    }
    private var domain: ClosedRange<Date> {
        let calendar = Calendar.current
        let first = intervals.map(\.start).min() ?? now, last = intervals.compactMap(\.end).max() ?? now
        let lower = calendar.dateInterval(of: .hour, for: first)?.start ?? first
        var upper = calendar.dateInterval(of: .hour, for: last.addingTimeInterval(-1))?.end ?? last
        if upper.timeIntervalSince(lower) < 3 * 3600 { upper = lower.addingTimeInterval(3 * 3600) }
        return lower...upper
    }
    private var chart: some View {
        GeometryReader { geo in
            let domain = domain
            let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
            // A 2pt surface gap between touching segments, expressed in seconds at the current width.
            let gap = span / max(Double(geo.size.width), 1) * 2
            Chart {
                ForEach(intervals) { item in
                    let end = item.end ?? now
                    let touchesNext = intervals.contains { $0.id != item.id && abs($0.start.timeIntervalSince(end)) < 1 }
                    BarMark(xStart: .value("Start", item.start),
                            xEnd: .value("End", touchesNext && end.timeIntervalSince(item.start) > gap * 2 ? end.addingTimeInterval(-gap) : end),
                            y: .value("Day", "Day"), height: .fixed(28))
                        // Backfilled work is drawn lighter, so time added afterwards never looks like timed work.
                        .foregroundStyle(item.kind.color.opacity(item.backfilled ? 0.45 : 1))
                        .cornerRadius(4)
                        .opacity(hovered == nil || hovered == item.id ? 1 : 0.45)
                        .accessibilityLabel(item.backfilled ? "\(item.kind.label), backfilled" : item.kind.label)
                        .accessibilityValue("\(item.start.formatted(date: .omitted, time: .shortened)) to \(end.formatted(date: .omitted, time: .shortened)), \(WorkStats.format(item.seconds(at: now)))")
                }
                ForEach(events) { event in
                    RuleMark(x: .value("Event", event.at))
                        .foregroundStyle(Self.eventColor)
                        .lineStyle(StrokeStyle(lineWidth: hoveredEvent == event.id ? 2.5 : 1.5))
                        .annotation(position: .top, spacing: 0) {
                            Circle().fill(Self.eventColor).frame(width: hoveredEvent == event.id ? 8 : 6)
                        }
                        .accessibilityLabel("Event")
                        .accessibilityValue("\(event.at.formatted(date: .omitted, time: .shortened)), \(event.text)")
                }
            }
            .chartXScale(domain: domain)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: span > 10 * 3600 ? 2 : 1)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(.primary.opacity(0.08))
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
            .chartOverlay { proxy in
                HistoryHoverOverlay(proxy: proxy, onHover: { point in
                    // A tick is only a couple of points wide, so the nearest one within reach wins over the bar.
                    hoveredEvent = point.flatMap { point in
                        events.compactMap { event in proxy.position(forX: event.at).map { (event.id, abs($0 - point.x)) } }
                            .filter { $0.1 <= Self.tickReach }.min { $0.1 < $1.1 }?.0
                    }
                    let time = point.flatMap { proxy.value(atX: $0.x, as: Date.self) }
                    hovered = hoveredEvent != nil ? nil : time.flatMap { t in intervals.first { $0.start <= t && t < ($0.end ?? now) } }?.id
                }) { _ in
                    if let event = events.first(where: { $0.id == hoveredEvent }) {
                        HistoryTooltip {
                            HStack(spacing: 6) {
                                Image(systemName: "flag.fill").foregroundStyle(Self.eventColor)
                                Text(event.at.formatted(date: .omitted, time: .shortened)).fontWeight(.semibold)
                            }
                            Text(event.text).frame(maxWidth: 260, alignment: .leading)
                        }
                    } else if let item = intervals.first(where: { $0.id == hovered }) {
                        HistoryTooltip {
                            HStack(spacing: 6) {
                                HistorySwatch(color: item.kind.color)
                                Text("\(item.kind.label)\(item.backfilled ? " (backfilled)" : "") · \(WorkStats.format(item.seconds(at: now)))").fontWeight(.semibold)
                            }
                            Text("\(item.start.formatted(date: .omitted, time: .shortened)) – \((item.end ?? now).formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
                            if let reason = item.reason { Text("“\(reason)”").frame(maxWidth: 260, alignment: .leading) }
                        }
                    }
                }
            }
        }.frame(height: 76)
    }
}

