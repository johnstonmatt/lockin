import SwiftUI
import LockInCore

/// A task in the day review: its title and link, whether it's done, and whether it carries into the next session.
struct ReviewTaskEditor: View {
    @Binding var todo: Todo
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle("Done", isOn: $todo.completed).toggleStyle(.checkbox)
                TextField("What are you working on?", text: $todo.title).textFieldStyle(.lockIn())
            }
            HStack {
                TaskLinkField(link: $todo.link)
                Toggle("Next session", isOn: $todo.rollForward).toggleStyle(.checkbox)
            }
            LinkRequirementNote(link: todo.link)
        }.padding(.vertical, 6)
    }
}
struct PlannerView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Card {
            Text(Date(), format: .dateTime.weekday(.wide).month(.wide).day()).font(.subheadline).foregroundStyle(.secondary)
            Text("Plan your session").font(.title2)
            SessionWorkSummary()
            Divider()
            HStack {
                Text("Hours of work")
                TextField("Hours", value: $store.plannedHours, format: .number).multilineTextAlignment(.center).textFieldStyle(.lockIn()).frame(width: 80)
                Stepper("", value: $store.plannedHours, in: 0.25...24, step: 0.25).labelsHidden()
                Spacer()
                let minutes = store.profile.breakMinutesPerHour
                Text(minutes > 0 ? "Earns \(WorkStats.format(store.journal.hours * Double(minutes) * 60)) of break" : WorkLog.breakRateText(minutesPerHour: 0))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("The timer counts work only. Breaks and justified pauses extend the session. Earned break time belongs to this session and does not carry forward.").font(.caption).foregroundStyle(.secondary)
            if store.week == nil {
                HStack {
                    Text("Hours this week")
                    TextField("Hours", value: $store.plannedWeekHours, format: .number).multilineTextAlignment(.center).textFieldStyle(.lockIn()).frame(width: 80)
                    Stepper("", value: $store.plannedWeekHours, in: 1...168, step: 1).labelsHidden()
                    Spacer()
                    Text("A day off takes \(WorkStats.format(store.journal.weekTargetHours * 3600 / Double(WorkWeek.workdays)))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle("Hardcore Mode", isOn: $store.lockSession).toggleStyle(.checkbox)
            Button(store.week == nil ? "Start week" : "Start session", systemImage: "play.fill") { store.attempt { try store.start() } }.buttonStyle(.pointer(.borderedProminent)).controlSize(.large)
                .help(store.week == nil ? "Start the week and its first session." : "")
        }
    }
}
struct PauseView: View {
    @EnvironmentObject var store: Store
    @State private var reason = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Why are you pausing?", systemImage: "pause.circle").font(.title2)
            Text("Pauses don’t spend earned break time. Your reason and the time away will be saved in the session journal.").foregroundStyle(.secondary)
            TextEditor(text: $reason).frame(height: 100).lockInEditor()
                .submitsOnReturn { if !reason.isBlank { store.attempt { try store.pause(reason: reason) } } }
            HStack { Button("Cancel") { store.showPause = false }.keyboardShortcut(.cancelAction); Spacer(); Button("Pause session") { store.attempt { try store.pause(reason: reason) } }.buttonStyle(.pointer(.borderedProminent)).keyboardShortcut(.defaultAction).disabled(reason.isBlank) }
        }.padding(28).frame(width: 480).clearsFieldFocusOnClick()
    }
}
struct EndSessionView: View {
    @EnvironmentObject var store: Store
    @State private var reason = "Starting a new day"
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Start a new day?", systemImage: "sunrise").font(.title2)
            if let log = store.workLog {
                Text("This ends the current session with \(WorkStats.clock(log.remaining(at: store.now))) of its work target left. You’ll review it, choose which tasks carry forward, then plan a fresh session.").foregroundStyle(.secondary)
            }
            Text("Reason (saved in the session journal)").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $reason).frame(height: 80).lockInEditor()
                .submitsOnReturn { if !reason.isBlank { store.attempt { try store.endSession(reason: reason) } } }
            HStack {
                Button("Cancel") { store.showEndSession = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("End session & review") { store.attempt { try store.endSession(reason: reason) } }.buttonStyle(.pointer(.borderedProminent))
                    .keyboardShortcut(.defaultAction)
                    .disabled(reason.isBlank)
            }
        }.padding(28).frame(width: 480).clearsFieldFocusOnClick()
    }
}
struct DayReviewView: View {
    @EnvironmentObject var store: Store
    private var day: Date { store.reviewIndex.map { store.journal.sessions[$0].lastActiveAt } ?? store.now }
    private var stats: WorkStats { WorkStats(sessions: store.journal.sessions, now: store.now) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Your day, in focus").font(.largeTitle)
            Text(day, format: .dateTime.weekday(.wide).month().day()).foregroundStyle(.secondary)
            let range = stats.day(containing: day)
            DayTimeline(intervals: stats.intervals(in: range), events: stats.events(in: range), now: store.now)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if store.reviewIndex != nil {
                        Text("Update your TODOs").font(.headline)
                        Text("Choose “Next session” for each task you want to carry forward. It will be copied into the next plan; this session’s record stays intact.").font(.caption).foregroundStyle(.secondary)
                        ForEach($store.reviewTasks) { $todo in ReviewTaskEditor(todo: $todo) }
                        Button("Add task", systemImage: "plus") { store.reviewTasks.append(Todo()) }
                    }
                }
            }.frame(minHeight: 140)
            HStack { Text("Saved locally in ~/.lockin").font(.caption).foregroundStyle(.secondary); Spacer(); Button("Save & plan next session") { store.completeReview() }.buttonStyle(.pointer(.borderedProminent)) }
        }.padding(28).frame(width: 720, height: 660).clearsFieldFocusOnClick()
        .interactiveDismissDisabled()
    }
}
