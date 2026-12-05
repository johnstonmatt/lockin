import Foundation
import LockInCore

extension Store {
    /// The plan's work target, saved as it's edited.
    var plannedHours: Double {
        get { journal.hours }
        set { if newValue.isFinite { attempt { try commitJournal { $0.hours = newValue } } } }
    }
    /// The pending review's tasks, saved as they're edited so a review survives quitting.
    var reviewTasks: [Todo] {
        get { reviewIndex.map { journal.sessions[$0].todos } ?? [] }
        set {
            guard let index = reviewIndex else { return }
            attempt { try commitJournal { $0.sessions[index].todos = newValue } }
        }
    }
    func completeReview() {
        guard let index = reviewIndex, journal.sessions[index].todos.allSatisfy(\.validLink) else { message = "Check the task links before saving."; return }
        let saved = attempt {
            try commitJournal { journal in
                journal.setPlan(journal.sessions[index].rolledTodos)
                journal.sessions[index].reviewed = true
                journal.pendingReviewID = nil
            }
        }
        if saved { showReview = false }
    }
    /// Records an event on the running session, e.g. from `lockin event add`.
    func addEvent(_ text: String) throws {
        guard let index = journal.openSessionIndex else { throw LockInError("No session is running. Events are recorded on the running session.") }
        var log = journal.sessions[index]
        guard log.addEvent(text, at: clock()) else { throw LockInError("An event needs some text.") }
        try commitJournal { $0.sessions[index] = log }
    }
}
