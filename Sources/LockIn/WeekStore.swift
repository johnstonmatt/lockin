import Foundation
import LockInCore

extension Store {
    /// The week under way. Starting a session starts one if none is.
    var week: WorkWeek? { journal.openWeek }
    var weekWorked: Double { week?.worked(in: journal.sessions, at: now) ?? 0 }
    var weekTargetReached: Bool { week?.targetReached(in: journal.sessions, at: now) == true }
    /// The target the next week starts with, saved as it's edited.
    var plannedWeekHours: Double {
        get { journal.weekTargetHours }
        set { if WorkWeek.isValidTarget(hours: newValue) { attempt { try commitJournal { $0.weekTargetHours = newValue } } } }
    }
    /// "22h 34m of 40h · 17h 26m left": the week's progress in a line.
    var weekProgressText: String? {
        guard let week else { return nil }
        let progress = "\(WorkStats.format(weekWorked)) of \(WorkStats.format(week.effectiveTarget))"
        return weekTargetReached ? progress + " · target reached" : progress + " · \(WorkStats.format(week.remaining(in: journal.sessions, at: now))) left"
    }

    func takeDayOff(_ day: Int, reason: String) throws {
        try changeWeek { try $0.takeDayOff(day, reason: reason) }
        showDayOff = false
    }
    func cancelDayOff(_ day: Int) throws {
        try changeWeek { try $0.cancelDayOff(day) }
    }
    /// Ends the week: freely once its target is reached, with a reason before. Sessions belong to a week, so the
    /// running one must be finished first.
    func endWeek(reason: String? = nil) throws {
        guard journal.openWeekIndex != nil else { throw NotApplicable("No week is running.") }
        if workLog != nil { throw LockInError("Finish or end the running session before ending the week.") }
        now = clock()
        let sessions = journal.sessions, now = now
        try changeWeek { try $0.end(at: now, reason: reason, sessions: sessions) }
        showEndWeek = false
    }
    private func changeWeek(_ change: (inout WorkWeek) throws -> Void) throws {
        guard let index = journal.openWeekIndex else { throw NotApplicable("No week is running. Starting a session starts one.") }
        var week = journal.weeks[index]
        try change(&week)
        try commitJournal { $0.weeks[index] = week }
    }
}
