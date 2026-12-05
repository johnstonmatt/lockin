import SwiftUI
import Charts
import LockInCore

/// The small colored square that keys a phase in legends and tooltips.
struct HistorySwatch: View {
    let color: Color
    var body: some View { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9) }
}

struct HistoryLegendKey<Swatch: View>: View {
    let label: String
    @ViewBuilder let swatch: Swatch
    var body: some View { HStack(spacing: 6) { swatch; Text(label) } }
}

struct HistoryTooltip<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 3) { content }
            .font(.caption).padding(.horizontal, 10).padding(.vertical, 7)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
            .fixedSize().allowsHitTesting(false)
    }
}

/// Pointer tracking over a chart's plot area, plus a tooltip that stays inside the chart.
struct HistoryHoverOverlay<Tip: View>: View {
    let proxy: ChartProxy
    let onHover: (CGPoint?) -> Void
    var onTap: (() -> Void)?
    @ViewBuilder let tooltip: (CGPoint) -> Tip
    @State private var point: CGPoint?
    var body: some View {
        GeometryReader { geo in
            let plot = proxy.plotFrame.map { geo[$0] } ?? CGRect(origin: .zero, size: geo.size)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let location) = phase {
                            point = location
                            onHover(CGPoint(x: location.x - plot.minX, y: location.y - plot.minY))
                        } else { point = nil; onHover(nil) }
                    }
                    .onTapGesture { onTap?() }
                if let point {
                    tooltip(point)
                        .position(x: min(max(point.x, 110), geo.size.width - 110), y: max(point.y - 44, 24))
                }
            }
        }
    }
}

