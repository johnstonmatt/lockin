import SwiftUI
import Charts
import LockInCore

struct HoursChart: View {
    let period: HistoryPeriod
    let buckets: [HistoryBucket]
    let onSelect: (Date) -> Void
    @State private var hovered: Date?
    private var unit: Calendar.Component { period.bucket }
    private var barWidth: CGFloat { period == .month ? 12 : 24 }
    var body: some View {
        Chart {
            ForEach(buckets) { bucket in
                // Overtime stacks on top of regular work.
                ForEach([WorkPhase.work, .overtime], id: \.self) { phase in
                    let base = phase == .overtime ? bucket.totals[.work] : 0
                    if bucket.totals[phase] > 0 {
                        BarMark(x: .value("Date", bucket.start, unit: unit), yStart: .value("Hours", base / 3600),
                                yEnd: .value("Hours", (base + bucket.totals[phase]) / 3600), width: .fixed(barWidth))
                            .foregroundStyle(phase.color)
                            .cornerRadius(4)
                            .opacity(emphasis(bucket.start))
                            .accessibilityLabel(label(bucket.start) + (phase == .overtime ? ", overtime" : ""))
                            .accessibilityValue(phase == .overtime ? WorkStats.format(bucket.totals[.overtime]) : workedText(bucket))
                    }
                }
                if bucket.target > 0 {
                    RectangleMark(x: .value("Date", bucket.start, unit: unit), y: .value("Planned", bucket.target / 3600),
                                  width: .fixed(barWidth + 8), height: .fixed(2))
                        .foregroundStyle(Color.primary)
                        .accessibilityHidden(true)
                }
            }
        }
        .chartXScale(domain: (buckets.first?.start ?? .now)...(buckets.last?.end ?? .now))
        .chartXAxis {
            AxisMarks(values: .stride(by: unit, count: period == .month ? 5 : 1)) { _ in
                AxisValueLabel(format: format, centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { if let h = value.as(Double.self) { Text("\(h.formatted())h") } }
            }
        }
        .chartOverlay { proxy in
            HistoryHoverOverlay(proxy: proxy, onHover: { point in
                hovered = point.flatMap { proxy.value(atX: $0.x, as: Date.self) }.flatMap(bucket(at:))?.start
            }, onTap: {
                if period != .year, let hovered { onSelect(hovered) }
            }) { _ in
                if let start = hovered, let bucket = bucket(at: start) {
                    HistoryTooltip {
                        Text(label(bucket.start)).fontWeight(.semibold)
                        Text(workedText(bucket))
                        if bucket.totals[.overtime] > 0 {
                            Text("including \(WorkStats.format(bucket.totals[.overtime])) overtime").foregroundStyle(WorkPhase.overtime.color)
                        }
                        if bucket.totals[.break] + bucket.totals[.pause] > 0 {
                            Text("\(WorkStats.format(bucket.totals[.break])) break · \(WorkStats.format(bucket.totals[.pause])) paused").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(height: 220)
    }
    private func workedText(_ bucket: HistoryBucket) -> String {
        "\(WorkStats.format(bucket.totals.worked)) worked" + (bucket.target > 0 ? " of \(WorkStats.format(bucket.target)) planned" : "")
    }
    private func bucket(at date: Date) -> HistoryBucket? { buckets.first { $0.start <= date && date < $0.end } }
    private func emphasis(_ start: Date) -> Double { hovered == nil || hovered == start ? 1 : 0.45 }
    private var format: Date.FormatStyle {
        switch period {
        case .week: return .dateTime.weekday(.abbreviated)
        case .month: return .dateTime.day()
        case .year: return .dateTime.month(.abbreviated)
        }
    }
    private func label(_ date: Date) -> String {
        period == .year ? date.formatted(.dateTime.month(.wide).year()) : date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

