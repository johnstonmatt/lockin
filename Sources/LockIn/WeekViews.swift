import SwiftUI
import LockInCore

/// The week under way: its progress against the target, its days off, and ending it.
struct WeekCard: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let week = store.week {
            Card {
                HStack(alignment: .firstTextBaseline) {
                    Text("This week").font(.headline)
                    Spacer()
                    Text("Started \(week.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(store.weekProgressText ?? "").monospacedDigit()
                    .foregroundStyle(store.weekTargetReached ? WorkPhase.overtime.color : .primary)
                ProgressView(value: min(store.weekWorked, week.effectiveTarget), total: max(week.effectiveTarget, 1)).tint(.green)
                ForEach(week.daysOff, id: \.day) { off in
                    HStack {
                        Label("\(DayOffView.name(off.day)) off: \(off.reason)", systemImage: "sun.max")
                        Spacer()
                        Button { store.attempt { try store.cancelDayOff(off.day) } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.pointer(.plain)).accessibilityLabel("Work day \(off.day) after all")
                            .help("Work day \(off.day) after all")
                    }.font(.callout)
                }
                HStack {
                    Button("Take a day off…", systemImage: "sun.max") { store.showDayOff = true }
                        .disabled(week.daysOff.count >= WorkWeek.workdays)
                    Spacer()
                    let help = store.workLog == nil ? "" : "Finish or end the running session first."
                    if store.weekTargetReached {
                        Button("End week", systemImage: "flag.checkered") { store.attempt { try store.endWeek() } }
                            .buttonStyle(.pointer(.borderedProminent)).tint(WorkPhase.overtime.color)
                            .disabled(store.workLog != nil).help(help)
                    } else {
                        Button("End week early…") { store.showEndWeek = true }
                            .disabled(store.workLog != nil).help(help)
                    }
                }
            }
        }
    }
}

/// Takes one of the week's workdays off, which lowers the target by a day's share.
struct DayOffView: View {
    @EnvironmentObject var store: Store
    @State private var day = 0
    @State private var reason = "Holiday"
    /// "Day 2 (Tue)".
    static func name(_ day: Int) -> String { "Day \(day) (\(WorkWeek.weekdayName(of: day)))" }
    private var available: [Int] {
        let taken = Set(store.week?.daysOff.map(\.day) ?? [])
        return (1...WorkWeek.workdays).filter { !taken.contains($0) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Take a day off", systemImage: "sun.max").font(.title2)
            if let week = store.week {
                Text("Days are numbered by their place in your week, not by date. A day off takes \(WorkStats.format(week.dayOffSeconds)) from this week’s target.").foregroundStyle(.secondary)
            }
            Picker("Day", selection: $day) {
                ForEach(available, id: \.self) { Text(Self.name($0)).tag($0) }
            }.frame(width: 220)
            Text("Reason (saved with the week)").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $reason).frame(height: 60).lockInEditor()
            HStack {
                Button("Cancel") { store.showDayOff = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Take day off") { store.attempt { try store.takeDayOff(day, reason: reason) } }
                    .buttonStyle(.pointer(.borderedProminent)).keyboardShortcut(.defaultAction)
                    .disabled(reason.isBlank || !available.contains(day))
            }
        }.padding(28).frame(width: 480).clearsFieldFocusOnClick()
        .onAppear { day = available.last ?? 0 }
    }
}

/// Ends the week before its target, with a reason, as ending a session early does.
struct EndWeekView: View {
    @EnvironmentObject var store: Store
    @State private var reason = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("End the week early?", systemImage: "calendar.badge.minus").font(.title2)
            if let week = store.week {
                Text("\(WorkStats.format(week.remaining(in: store.journal.sessions, at: store.now))) of this week’s target is left. The next session starts a new week.").foregroundStyle(.secondary)
            }
            Text("Reason (saved with the week)").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $reason).frame(height: 80).lockInEditor()
                .submitsOnReturn { if !reason.isBlank { store.attempt { try store.endWeek(reason: reason) } } }
            HStack {
                Button("Cancel") { store.showEndWeek = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("End week") { store.attempt { try store.endWeek(reason: reason) } }.buttonStyle(.pointer(.borderedProminent))
                    .keyboardShortcut(.defaultAction).disabled(reason.isBlank)
            }
        }.padding(28).frame(width: 480).clearsFieldFocusOnClick()
    }
}
