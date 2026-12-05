import SwiftUI
import Charts
import LockInCore

struct RhythmChart: View {
    let stats: WorkStats
    let cells: [RhythmCell]
    @State private var hovered: RhythmCell.ID?
    var body: some View {
        let worked = cells.filter { $0.seconds > 0 }
        if worked.isEmpty {
            Text("No work recorded in this period.").foregroundStyle(.secondary)
        } else {
            let lowest = worked.map(\.hour).min()!, highest = worked.map(\.hour).max()!
            let first = max(0, min(lowest, highest - 7)), last = min(23, max(highest, first + 7))
            let peak = worked.map(\.seconds).max()!
            let symbols = stats.calendar.shortWeekdaySymbols
            let shown = cells.filter { (first...last).contains($0.hour) }
            VStack(alignment: .leading, spacing: 12) {
                let order = stats.orderedWeekdays
                // Numeric grid: rows are weekday positions (first weekday on top), columns are hours.
                Chart(shown) { cell in
                    let row = Double(6 - (order.firstIndex(of: cell.weekday) ?? 0))
                    RectangleMark(xStart: .value("Hour", Double(cell.hour) + 0.04), xEnd: .value("Hour", Double(cell.hour) + 0.96),
                                  yStart: .value("Day", row + 0.08), yEnd: .value("Day", row + 0.92))
                        .foregroundStyle(fill(cell.seconds, peak: peak))
                        .cornerRadius(3)
                        .opacity(hovered == nil || hovered == cell.id ? 1 : 0.6)
                        .accessibilityLabel("\(symbols[cell.weekday - 1]) \(hourLabel(cell.hour))")
                        .accessibilityValue(WorkStats.format(cell.seconds))
                }
                .chartXScale(domain: Double(first)...Double(last + 1))
                .chartYScale(domain: 0.0...7.0)
                .chartXAxis {
                    AxisMarks(values: (first...last).map { Double($0) + 0.5 }) { value in
                        AxisValueLabel { if let x = value.as(Double.self) { Text(hourLabel(Int(x))) } }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: (0..<7).map { Double($0) + 0.5 }) { value in
                        AxisValueLabel { if let y = value.as(Double.self) { Text(symbols[order[6 - Int(y)] - 1]) } }
                    }
                }
                .chartOverlay { proxy in
                    HistoryHoverOverlay(proxy: proxy, onHover: { point in
                        guard let point, let x = proxy.value(atX: point.x, as: Double.self),
                              let y = proxy.value(atY: point.y, as: Double.self), (0..<7).contains(Int(y)) else { hovered = nil; return }
                        hovered = shown.first { $0.hour == Int(x) && $0.weekday == order[6 - Int(y)] }?.id
                    }) { _ in
                        if let cell = shown.first(where: { $0.id == hovered }) {
                            HistoryTooltip {
                                Text("\(stats.calendar.weekdaySymbols[cell.weekday - 1]) · \(hourLabel(cell.hour))–\(hourLabel((cell.hour + 1) % 24))").fontWeight(.semibold)
                                Text(cell.seconds > 0 ? "\(WorkStats.format(cell.seconds)) worked" : "No work").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(height: 210)
                HStack(spacing: 6) {
                    Text("Less")
                    ForEach([0.0, 0.25, 0.5, 0.75, 1], id: \.self) { step in
                        RoundedRectangle(cornerRadius: 2).fill(fill(step * peak, peak: peak)).frame(width: 12, height: 12)
                    }
                    Text("More")
                    Spacer()
                    if let top = worked.max(by: { $0.seconds < $1.seconds }) {
                        Text("Peak: \(stats.calendar.weekdaySymbols[top.weekday - 1]) around \(hourLabel(top.hour)) · \(WorkStats.format(top.seconds))").foregroundStyle(.secondary)
                    }
                }.font(.caption)
            }
        }
    }
    /// One-hue sequential ramp: tinted toward the work color as minutes grow; empty hours stay a quiet track.
    private func fill(_ seconds: Double, peak: Double) -> Color {
        guard seconds > 0, peak > 0 else { return .primary.opacity(0.05) }
        return WorkPhase.work.color.opacity(0.2 + 0.8 * min(1, seconds / peak))
    }
    private func hourLabel(_ hour: Int) -> String {
        stats.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now)!.formatted(.dateTime.hour())
    }
}

