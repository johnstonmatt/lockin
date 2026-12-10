import Foundation
import LockInCore

/// A parsed command line.
enum Invocation: Equatable {
    case open
    case help
    case status(json: Bool)
    case tasks
    case history(count: Int)
    case week
    /// Counts the break down in the terminal as well as starting it.
    case takeBreak
    case upgrade
    /// Sent to the app as it is.
    case remote(RemoteCommand)
    // Task numbers are 1-based positions in `lockin tasks`, resolved to IDs just before sending.
    case updateTask(number: Int, WorkInput)
    case setTaskCompleted(number: Int, completed: Bool)
    case deleteTask(number: Int)
    /// Resolved against the time it's sent, so "23:00-now" means now.
    case backfill(range: String)
}

struct UsageError: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

let usage = """
    Usage: lockin [command]

    With no command, shows the status.
    Quote text that contains spaces: lockin pause "lunch with Sam"

    Session
      status [--json]          Phase, time left, break balance and tasks
      open                     Open the Lock In window
      start [--hours H]        Start a session from the plan, optionally setting its work target
      pause <reason>           Pause work, recording why
      break                    Take earned break time and count it down; Ctrl-C ends it early
      resume                   Get back to work after a break or pause
      finish                   End a session that has reached its target
      end <reason>             End a session early, e.g. "Starting a new day"

    Tasks (the running session's, or the next session's plan)
      tasks                    List tasks with their numbers
      task add <task>          <task> is "<title>", "<link>", or "<title> - <link>"
      task <n> <task>          Change task n's title, link, or both
      task done <n>            Check off a task during a session
      task undo <n>            Mark a task not done
      task rm <n>              Remove a task

    Week (starting a session starts one)
      week                     Work this week against its target, and days off
      week off <day> <reason>  Take workday 1-5 off, lowering the target by a fifth
      week on <day>            Work a day you'd taken off after all
      week end [<reason>]      End the week between sessions; a reason is needed
                               before its target is reached

    Events
      event add <text>         Record something that happened during the session, with the time

    History
      history [-n N]           The last N sessions (default 7)
      backfill <range>         Record time you worked without Lock In counting it, such as
                               9:00-10:30, 22:30-01:15 (past midnight), 23:00-now, or
                               2026-11-03T22:30-2026-11-04T01:15. Times without a date
                               mean their most recent occurrence.
      backfill --undo          Remove the last backfill

    upgrade                    Install the latest release from GitHub

    Commands that change a session are carried out by the Lock In app, which is
    launched in the background if it isn't running.
    """

func parse(_ arguments: [String]) throws -> Invocation {
    var args = arguments
    guard !args.isEmpty else { return .status(json: false) }
    let command = args.removeFirst()
    switch command {
    case "open": try noMore(args, command); return .open
    case "help", "-h", "--help": return .help
    case "status":
        let json = take(flag: "--json", from: &args)
        try noMore(args, command); return .status(json: json)
    case "tasks": try noMore(args, command); return .tasks
    case "history", "log":
        let count = try take(option: ["-n", "--count"], from: &args).map { value -> Int in
            guard let n = Int(value), n > 0 else { throw UsageError("-n needs a positive whole number.") }
            return n
        } ?? 7
        try noMore(args, command); return .history(count: count)
    case "start":
        let hours = try take(option: ["--hours"], from: &args).map { value -> Double in
            guard let hours = Double(value), JournalState.isValidTarget(hours: hours) else {
                throw UsageError("--hours needs a number between 0 and 24.")
            }
            return hours
        }
        try noMore(args, command); return .remote(.start(hours: hours))
    case "pause": return .remote(.pause(reason: try single(args, "pause", missing: "Say why you're pausing: lockin pause <reason>")))
    case "break": try noMore(args, command); return .takeBreak
    case "resume": try noMore(args, command); return .remote(.resume)
    case "finish": try noMore(args, command); return .remote(.finish)
    case "end": return .remote(.end(reason: try single(args, "end", missing: "Say why you're ending early: lockin end <reason>")))
    case "task": return try parseTask(args)
    case "event": return try parseEvent(args)
    case "week": return try parseWeek(args)
    case "upgrade": try noMore(args, command); return .upgrade
    case "backfill":
        if take(flag: "--undo", from: &args) { try noMore(args, command); return .remote(.undoBackfill) }
        return .backfill(range: try single(args, "backfill", missing: "Give the time range you worked: lockin backfill 9:00-10:30"))
    default: throw UsageError("Unknown command “\(command)”. Run lockin help.")
    }
}

private func parseTask(_ arguments: [String]) throws -> Invocation {
    var args = arguments
    guard !args.isEmpty else { throw UsageError("Usage: lockin task add|<n>|done|undo|rm …") }
    let action = args.removeFirst()
    if let n = Int(action) {
        guard n > 0 else { throw UsageError("Task numbers start at 1. Run lockin tasks to see them.") }
        let text = try single(args, "task \(n)", missing: "Give the new title or link: lockin task \(n) \"<title> - <link>\"")
        return .updateTask(number: n, try parseWorkInput(text))
    }
    switch action {
    case "add":
        let text = try single(args, "task add", missing: "Give the task a title or link: lockin task add \"<title> - <link>\"")
        return .remote(.addTask(try parseWorkInput(text)))
    case "done": return .setTaskCompleted(number: try number(args, action), completed: true)
    case "undo", "undone": return .setTaskCompleted(number: try number(args, action), completed: false)
    case "rm", "remove", "delete": return .deleteTask(number: try number(args, action))
    default: throw UsageError("Unknown task action “\(action)”. Use add, a task number, done, undo or rm.")
    }
}

private func parseWeek(_ arguments: [String]) throws -> Invocation {
    var args = arguments
    guard !args.isEmpty else { return .week }
    let action = args.removeFirst()
    func day() throws -> Int {
        guard !args.isEmpty, let n = Int(args.removeFirst()), (1...WorkWeek.workdays).contains(n) else {
            throw UsageError("Give the workday's number, 1 to \(WorkWeek.workdays): lockin week \(action) <day>")
        }
        return n
    }
    switch action {
    case "off":
        let n = try day()
        return .remote(.takeDayOff(day: n, reason: try single(args, "week off \(n)", missing: "Say why: lockin week off \(n) <reason>")))
    case "on":
        let n = try day()
        try noMore(args, "week on \(n)"); return .remote(.cancelDayOff(day: n))
    case "end":
        if args.isEmpty { return .remote(.endWeek(reason: nil)) }
        return .remote(.endWeek(reason: try single(args, "week end", missing: "")))
    default: throw UsageError("Unknown week action “\(action)”. Use off, on or end.")
    }
}

private func parseEvent(_ arguments: [String]) throws -> Invocation {
    var args = arguments
    guard !args.isEmpty, args.removeFirst() == "add" else { throw UsageError("Usage: lockin event add <text>") }
    return .remote(.addEvent(text: try single(args, "event add", missing: "Say what happened: lockin event add \"<text>\"")))
}

/// Free text such as a reason or task: exactly one argument, so text with spaces must be quoted.
private func single(_ args: [String], _ command: String, missing: String) throws -> String {
    if args.count > 1 { throw UsageError("Quote text with spaces: lockin \(command) \"\(args.joined(separator: " "))\"") }
    guard let text = args.first, !text.isBlank else { throw UsageError(missing) }
    return text.trimmed
}

private func parseWorkInput(_ text: String) throws -> WorkInput {
    do { return try WorkInput(text) }
    catch { throw UsageError(error.localizedDescription) }
}

private func number(_ args: [String], _ action: String) throws -> Int {
    guard args.count == 1, let n = Int(args[0]), n > 0 else {
        throw UsageError("Give the task's number from lockin tasks: lockin task \(action) <n>")
    }
    return n
}

private func take(flag: String, from args: inout [String]) -> Bool {
    guard let index = args.firstIndex(of: flag) else { return false }
    args.remove(at: index); return true
}

private func take(option names: [String], from args: inout [String]) throws -> String? {
    guard let index = args.firstIndex(where: names.contains) else { return nil }
    guard index + 1 < args.count else { throw UsageError("\(args[index]) needs a value.") }
    let value = args[index + 1]
    args.removeSubrange(index...index + 1)
    return value
}

private func noMore(_ args: [String], _ command: String) throws {
    guard args.isEmpty else { throw UsageError("Unexpected “\(args.joined(separator: " "))” after \(command).") }
}
