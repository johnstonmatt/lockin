import SwiftUI
import Charts
import AppKit
import LockInCore

private let surface = Color(nsColor: .controlBackgroundColor)

struct HistoryView: View {
    @EnvironmentObject var store: Store
    @State private var period: HistoryPeriod = .week
    @State private var offset = 0
    /// The session chosen from the chart, the list or the arrows; otherwise the timeline shows the latest one.
    @State private var pinnedSession: UUID?

    var body: some View {
        let stats = WorkStats(sessions: store.journal.sessions, now: store.now)
        let range = stats.range(period, offset: offset)
        let totals = stats.totals(in: range)
        let buckets = stats.buckets(period, in: range)
        let session = focusSession(range: range)
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 12) {
                Picker("Period", selection: $period) {
                    ForEach(HistoryPeriod.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
                Spacer()
                if offset != 0 { Button("Now") { offset = 0; pinnedSession = nil } }
                Button { offset -= 1; pinnedSession = nil } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous \(period.rawValue.lowercased())")
                Text(title(range)).font(.headline).monospacedDigit().frame(minWidth: 150)
                Button { offset += 1; pinnedSession = nil } label: { Image(systemName: "chevron.right") }
                    .disabled(offset >= 0).accessibilityLabel("Next \(period.rawValue.lowercased())")
            }
            .onChange(of: period) { _, _ in offset = 0; pinnedSession = nil }

            if store.journal.sessions.isEmpty {
                Card {
                    Text("Your working hours will appear here").font(.headline)
                    Text("Plan and start a session on the Focus page. Every minute of work, break and pause is recorded and charted here.").foregroundStyle(.secondary)
                }
            } else {
                Summary(stats: stats, period: period, offset: offset, range: range, totals: totals, nounPhrase: nounPhrase,
                        week: period == .week ? week(in: range) : nil)
                Card {
                    Text(period == .year ? "Hours by month" : "Hours by day").font(.headline)
                    HoursChart(period: period, buckets: buckets) { pinnedSession = lastSession(startedOn: stats.day(containing: $0))?.id }
                    HStack(spacing: 18) {
                        HistoryLegendKey(label: "Worked") { HistorySwatch(color: WorkPhase.work.color) }
                        HistoryLegendKey(label: "Overtime") { HistorySwatch(color: WorkPhase.overtime.color) }
                        HistoryLegendKey(label: "Planned") { Rectangle().fill(Color.primary).frame(width: 12, height: 2) }
                        Spacer()
                        if period != .year { Text("Click a day to see its session unfold").foregroundStyle(.secondary) }
                    }.font(.caption)
                }
                if let session {
                    let sessions = store.journal.sessions
                    let index = sessions.firstIndex { $0.id == session.id } ?? 0
                    Card {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(timelineTitle(session)).font(.headline)
                                Text(SessionTimeline.summary(session, now: store.now)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer()
                            if pinnedSession != nil { Button("Back to latest") { pinnedSession = nil }.buttonStyle(.pointer(.link)).font(.caption) }
                            Button { pinnedSession = sessions[index - 1].id } label: { Image(systemName: "chevron.left") }
                                .disabled(index == 0).accessibilityLabel("Previous session")
                            Button { pinnedSession = sessions[index + 1].id } label: { Image(systemName: "chevron.right") }
                                .disabled(index >= sessions.count - 1).accessibilityLabel("Next session")
                        }
                        DayTimeline(intervals: session.intervals, events: session.events, now: store.now)
                    }
                }
                Card {
                    Text("When you work").font(.headline)
                    RhythmChart(stats: stats, cells: stats.rhythm(in: range))
                }
                SessionList(sessions: stats.sessions(in: range).reversed(), now: store.now) { pinnedSession = $0.id }
            }
        }
    }

    /// The week started in `range`, else one running through it: a week can start on the evening before.
    private func week(in range: DateInterval) -> WorkWeek? {
        let weeks = store.journal.weeks
        return weeks.last { range.contains($0.startedAt) }
            ?? weeks.last { $0.startedAt < range.end && ($0.endedAt ?? store.now) > range.start }
    }
    /// The pinned session, else the latest one in the shown period: your last workday, however the calendar fell.
    private func focusSession(range: DateInterval) -> WorkLog? {
        let sessions = store.journal.sessions
        if let pinned = sessions.first(where: { $0.id == pinnedSession }) { return pinned }
        return sessions.last { $0.startedAt < range.end && ($0.endedAt ?? store.now) > range.start }
    }
    private func lastSession(startedOn day: DateInterval) -> WorkLog? {
        store.journal.sessions.last { day.contains($0.startedAt) }
    }
    private func timelineTitle(_ session: WorkLog) -> String {
        if session.endedAt == nil { return "How this session is unfolding" }
        if pinnedSession == nil { return "How your last session unfolded" }
        return "How this session unfolded"
    }
    private func title(_ range: DateInterval) -> String {
        let last = range.end.addingTimeInterval(-1)
        switch period {
        case .week: return "\(range.start.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))"
        case .month: return range.start.formatted(.dateTime.month(.wide).year())
        case .year: return range.start.formatted(.dateTime.year())
        }
    }
    private var nounPhrase: String {
        let noun = period.rawValue.lowercased()
        switch offset {
        case 0: return "this \(noun)"
        case -1: return "last \(noun)"
        default: return "in this \(noun)"
        }
    }
}

private struct Summary: View {
    let stats: WorkStats; let period: HistoryPeriod; let offset: Int
    let range: DateInterval; let totals: PhaseTotals; let nounPhrase: String
    let week: WorkWeek?
    var body: some View {
        // With a week record, "this week" means that week, which may not start or end at midnight.
        let worked = week.map { $0.worked(in: stats.sessions, at: stats.now) } ?? totals.worked
        let target = stats.target(in: range)
        let previous = stats.previousWork(period, offset: offset)
        let days = stats.daysWorked(in: range)
        Card {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Worked \(nounPhrase)").foregroundStyle(.secondary)
                    Text(WorkStats.format(worked)).font(.system(size: 52, weight: .semibold, design: .rounded))
                    if let week {
                        ProgressTrack(fraction: worked / max(week.effectiveTarget, 1)).frame(width: 260)
                        Text("\(Int((worked / max(week.effectiveTarget, 1) * 100).rounded()))% of the week’s \(WorkStats.format(week.effectiveTarget)) target").font(.callout).foregroundStyle(.secondary)
                        ForEach(week.daysOff, id: \.day) { off in
                            Label("\(DayOffView.name(off.day)) off: \(off.reason)", systemImage: "sun.max").font(.callout).foregroundStyle(.secondary)
                        }
                        Text(Self.status(week)).font(.callout).foregroundStyle(.secondary)
                    } else if target > 0 {
                        ProgressTrack(fraction: worked / target).frame(width: 260)
                        Text("\(Int((worked / target * 100).rounded()))% of \(WorkStats.format(target)) planned").font(.callout).foregroundStyle(.secondary)
                    }
                    if previous > 0 || worked > 0 {
                        let delta = worked - previous
                        Label("\(delta >= 0 ? "+" : "−")\(WorkStats.format(abs(delta))) vs \(offset == 0 ? "same point last" : "previous") \(period.rawValue.lowercased())",
                              systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 18) {
                    GridRow {
                        Stat(value: "\(days)", label: days == 1 ? "Day worked" : "Days worked")
                        Stat(value: days > 0 ? WorkStats.format(worked / Double(days)) : "—", label: "Average per day worked")
                    }
                    GridRow {
                        Stat(value: WorkStats.format(stats.longestStretch(in: range)), label: "Longest stretch")
                        Stat(value: WorkStats.format(totals[.break] + totals[.pause]), label: "Breaks and pauses")
                    }
                }.padding(.top, 6)
            }
        }
    }
}

extension Summary {
    /// "Mon 01:00 – Sat 05:12 · ended early: Sick"
    static func status(_ week: WorkWeek) -> String {
        let style = Date.FormatStyle().weekday(.abbreviated).hour().minute()
        let span = "\(week.startedAt.formatted(style)) – \(week.endedAt?.formatted(style) ?? "now")"
        return week.endReason.map { "\(span) · ended early: \($0)" } ?? span
    }
}

private struct Stat: View {
    let value: String; let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(minWidth: 130, alignment: .leading)
    }
}

private struct ProgressTrack: View {
    let fraction: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(WorkPhase.work.color.opacity(0.18))
                Capsule().fill(WorkPhase.work.color).frame(width: geo.size.width * min(1, max(0, fraction)))
            }
        }.frame(height: 8)
    }
}

private struct SessionList: View {
    let sessions: [WorkLog]
    let now: Date
    let onSelect: (WorkLog) -> Void
    var body: some View {
        Card {
            Text("Sessions").font(.headline)
            if sessions.isEmpty { Text("No sessions in this period.").foregroundStyle(.secondary) }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                ForEach(sessions) { session in
                    let worked = session.worked(at: now)
                    let totals = PhaseTotals(session.intervals, at: now)
                    GridRow(alignment: .center) {
                        Image(systemName: icon(session)).foregroundStyle(.secondary).help(status(session))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.startedAt, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                            Text(timeSpan(session)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        PhaseBar(totals: totals).frame(minWidth: 180)
                        Text("\(WorkStats.format(worked)) of \(WorkStats.format(session.targetSeconds))").monospacedDigit().gridColumnAlignment(.trailing)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(session) }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue("\(status(session)). \(WorkStats.format(totals[.break])) break, \(WorkStats.format(totals[.pause])) paused")
                }
            }
        }
    }
    private func icon(_ session: WorkLog) -> String {
        session.endedAt == nil ? "circle.dashed" : session.finishedNaturally ? "checkmark.circle" : "stop.circle"
    }
    private func status(_ session: WorkLog) -> String {
        session.endedAt == nil ? "In progress" : session.finishedNaturally ? "Target reached" : "Ended early"
    }
    private func timeSpan(_ session: WorkLog) -> String {
        let end = session.endedAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "now"
        return "\(session.startedAt.formatted(date: .omitted, time: .shortened)) – \(end)"
    }
}

/// Thin segmented bar: one session split by phase, separated by 2pt surface gaps.
private struct PhaseBar: View {
    let totals: PhaseTotals
    var body: some View {
        GeometryReader { geo in
            let parts = WorkPhase.allCases.filter { totals[$0] > 0 }
            let available = geo.size.width - CGFloat(max(0, parts.count - 1)) * 2
            HStack(spacing: 2) {
                ForEach(parts, id: \.self) { phase in
                    Rectangle().fill(phase.color).frame(width: max(1, available * totals[phase] / max(totals.total, 1)))
                }
            }
        }
        .frame(height: 8)
        .background(surface)
        .clipShape(Capsule())
        .help(WorkPhase.allCases.map { "\($0.label) \(WorkStats.format(totals[$0]))" }.joined(separator: " · "))
    }
}
