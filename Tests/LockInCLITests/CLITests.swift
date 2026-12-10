import XCTest
import LockInCore
@testable import LockInCLI
import LockInTestSupport

final class ParseTests: XCTestCase {
    func testCommands() throws {
        XCTAssertEqual(try parse([]), .status(json: false))
        XCTAssertEqual(try parse(["open"]), .open)
        XCTAssertEqual(try parse(["status", "--json"]), .status(json: true))
        XCTAssertEqual(try parse(["start"]), .remote(.start(hours: nil)))
        XCTAssertEqual(try parse(["start", "--hours", "6.5"]), .remote(.start(hours: 6.5)))
        XCTAssertEqual(try parse(["pause", "lunch with Sam"]), .remote(.pause(reason: "lunch with Sam")))
        XCTAssertEqual(try parse(["end", "Starting a new day"]), .remote(.end(reason: "Starting a new day")))
        XCTAssertEqual(try parse(["break"]), .takeBreak)
        XCTAssertEqual(try parse(["history", "-n", "3"]), .history(count: 3))
        XCTAssertEqual(try parse(["history"]), .history(count: 7))
        XCTAssertEqual(try parse(["upgrade"]), .upgrade)
        XCTAssertEqual(try parse(["task", "add", "Ship it"]), .remote(.addTask(WorkInput(title: "Ship it"))))
        XCTAssertEqual(try parse(["task", "2", "https://github.com/a/b/pull/3"]), .updateTask(number: 2, WorkInput(link: "https://github.com/a/b/pull/3")))
        XCTAssertEqual(try parse(["task", "done", "2"]), .setTaskCompleted(number: 2, completed: true))
        XCTAssertEqual(try parse(["task", "undo", "2"]), .setTaskCompleted(number: 2, completed: false))
        XCTAssertEqual(try parse(["task", "rm", "1"]), .deleteTask(number: 1))
        XCTAssertEqual(try parse(["event", "add", "Deployed to staging"]), .remote(.addEvent(text: "Deployed to staging")))
        XCTAssertThrowsError(try parse(["event"]))
        XCTAssertThrowsError(try parse(["event", "add"]))
        XCTAssertThrowsError(try parse(["event", "add", "two", "words"]), "text with spaces must be quoted")
        XCTAssertThrowsError(try parse(["event", "remove", "x"]))
        XCTAssertEqual(try parse(["week"]), .week)
        XCTAssertEqual(try parse(["week", "off", "2", "Remembrance Day"]), .remote(.takeDayOff(day: 2, reason: "Remembrance Day")))
        XCTAssertEqual(try parse(["week", "on", "2"]), .remote(.cancelDayOff(day: 2)))
        XCTAssertEqual(try parse(["week", "end"]), .remote(.endWeek(reason: nil)))
        XCTAssertEqual(try parse(["week", "end", "Sick"]), .remote(.endWeek(reason: "Sick")))
    }
    func testUsageErrors() {
        for args in [["pause"], ["pause", "  "], ["end"], ["start", "--hours", "25"], ["start", "--hours"], ["status", "extra"],
                     ["task"], ["task", "add"], ["task", "done", "0"], ["task", "done", "x"], ["task", "0", "x"], ["task", "2"],
                     ["history", "-n", "-1"], ["upgrade", "now"], ["bogus"],
                     ["week", "off"], ["week", "off", "6", "x"], ["week", "off", "2"], ["week", "on", "x"], ["week", "on", "2", "x"],
                     ["week", "end", "two", "words"], ["week", "later"],
                     ["task", "add", "Ship it", "--link", "https://linear.app/x/issue/A-1"]] {
            XCTAssertThrowsError(try parse(args), "\(args)")
        }
    }
    func testTextWithSpacesMustBeQuoted() {
        for (args, fix) in [(["pause", "lunch", "with", "Sam"], #"lockin pause "lunch with Sam""#),
                            (["end", "Starting", "a", "new", "day"], #"lockin end "Starting a new day""#),
                            (["task", "add", "Ship", "it"], #"lockin task add "Ship it""#),
                            (["task", "3", "New", "name"], #"lockin task 3 "New name""#)] {
            XCTAssertThrowsError(try parse(args)) { XCTAssertTrue(($0 as? UsageError)?.message.contains(fix) == true, "\($0)") }
        }
    }
}

final class ReportTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func todo(_ title: String, link: String = "", done: Bool = false) -> Todo {
        var todo = Todo(title: title); todo.link = link; todo.completed = done; return todo
    }
    private func snapshot(_ journal: JournalState, at offset: TimeInterval, locked: Bool = false) -> Snapshot {
        Snapshot(journal: journal, locked: locked, asOf: start.addingTimeInterval(offset), calendar: .utc)
    }

    func testWeekProgress() throws {
        var journal = JournalState()
        journal.weekTargetHours = 36
        XCTAssertEqual(snapshot(journal, at: 0).weekText, "No week running. Starting a session starts a 36h week.")
        var session = WorkLog(todos: [], targetSeconds: 8 * 3600, now: start)
        session.transition(to: .pause, at: start.addingTimeInterval(3 * 3600), reason: "Lunch")
        journal.sessions = [session]
        var week = WorkWeek(targetSeconds: 40 * 3600, now: start)
        try week.takeDayOff(2, reason: "Holiday")
        journal.weeks = [week]
        let report = snapshot(journal, at: 4 * 3600)
        XCTAssertEqual(report.weekLine, "This week: 3h of 32h · 29h left · day 2 off")
        XCTAssertTrue(report.statusText.contains("This week: 3h of 32h"), report.statusText)
        XCTAssertTrue(report.weekText.contains("Day 2 (\(WorkWeek.weekdayName(of: 2))): Holiday"), report.weekText)
        XCTAssertEqual(report.status.week?.remainingSeconds, 29 * 3600)
        XCTAssertTrue(report.statusJSON.contains(#""days_off""#), report.statusJSON)
    }

    func testWorkingStatusAndTaskNumbers() throws {
        var journal = JournalState()
        journal.sessions = [WorkLog(todos: [todo("Write docs", done: true), todo("Fix bug", link: "https://github.com/a/b/pull/1")],
                                    targetSeconds: 8 * 3600, now: start)]
        let status = snapshot(journal, at: 2 * 3600, locked: true)
        XCTAssertTrue(status.statusText.contains("Working · 06:00:00 left of 8h"), status.statusText)
        XCTAssertTrue(status.statusText.contains("Worked 2h of 8h · break balance 10m · Hardcore Mode"), status.statusText)
        XCTAssertTrue(status.statusText.contains("  1. [x] Write docs"))
        XCTAssertTrue(status.statusText.contains("  2. [ ] Fix bug — https://github.com/a/b/pull/1"))
        XCTAssertEqual(try status.task(number: 2).title, "Fix bug")
        XCTAssertThrowsError(try status.task(number: 3))
        XCTAssertFalse(status.statusText.contains("Events"), "no heading without events")
        XCTAssertTrue(status.statusJSON.contains(#""events" : ["#), status.statusJSON)
    }

    func testStatusShowsRecentEvents() throws {
        var journal = JournalState()
        var log = WorkLog(todos: [todo("Ship")], targetSeconds: 8 * 3600, now: start)
        for minute in 1...7 { _ = log.addEvent("Event \(minute)", at: start.addingTimeInterval(Double(minute) * 60)) }
        journal.sessions = [log]
        let status = snapshot(journal, at: 3600)
        XCTAssertTrue(status.statusText.contains("Events (latest 5 of 7)"), status.statusText)
        XCTAssertFalse(status.statusText.contains("Event 2"), "older events are left to the session file")
        XCTAssertTrue(status.statusText.contains("Event 3"))
        XCTAssertTrue(status.statusText.hasSuffix("Event 7"), status.statusText)
        let json = try JSONSerialization.jsonObject(with: Data(status.statusJSON.utf8)) as? [String: Any]
        let events = try XCTUnwrap(json?["events"] as? [[String: Any]])
        XCTAssertEqual(events.count, 7, "JSON has every event")
        XCTAssertEqual(events.first?["text"] as? String, "Event 1")
        XCTAssertNotNil(events.first?["at"] as? String)
    }

    func testPausedAndNotRunning() {
        var journal = JournalState()
        var log = WorkLog(todos: [todo("A")], targetSeconds: 3600, now: start)
        _ = log.pause(reason: "lunch", at: start.addingTimeInterval(600))
        journal.sessions = [log]
        var status = snapshot(journal, at: 900)
        status.appRunning = false
        XCTAssertTrue(status.statusText.contains("Paused since"))
        XCTAssertTrue(status.statusText.contains("“lunch”"))
        XCTAssertTrue(status.statusText.contains("Lock In isn't running"))
        XCTAssertEqual(status.status.phase, "pause")
        XCTAssertEqual(status.status.pauseReason, "lunch")
        XCTAssertEqual(status.status.workedSeconds, 600)
    }

    func testOvertimeUnlocksHardcore() {
        var journal = JournalState()
        var log = WorkLog(todos: [todo("A")], targetSeconds: 3600, now: start)
        log.advance(at: start.addingTimeInterval(4000))
        journal.sessions = [log]
        let status = snapshot(journal, at: 4000, locked: true)
        XCTAssertTrue(status.statusText.contains("Overtime · +00:06:40 past the 1h target"), status.statusText)
        XCTAssertFalse(status.statusText.contains("Hardcore"))
        XCTAssertFalse(status.status.locked)
    }

    func testNoSessionShowsPlanWithoutBlankRows() throws {
        var journal = JournalState()
        journal.hours = 6
        journal.draft = [todo("Plan this"), Todo()]
        let status = snapshot(journal, at: 0)
        XCTAssertTrue(status.statusText.hasPrefix("No session running. Plan: 6h · 1 task."), status.statusText)
        XCTAssertTrue(status.tasksText.contains("  1. Plan this"))
        XCTAssertNil(status.status.phase)
        XCTAssertTrue(status.statusJSON.contains("\"title\" : \"Plan this\""))
        journal.pendingReviewID = UUID()
        XCTAssertTrue(snapshot(journal, at: 0).statusText.contains("waiting for review"))
    }

    func testHistoryNewestFirst() {
        var journal = JournalState()
        var first = WorkLog(todos: [todo("A", done: true)], targetSeconds: 3600, now: start)
        first.advance(at: start.addingTimeInterval(3600 + 600))
        _ = first.complete(at: start.addingTimeInterval(3600 + 600))
        var second = WorkLog(todos: [todo("B")], targetSeconds: 7200, now: start.addingTimeInterval(86_400))
        _ = second.endEarly(reason: "Starting a new day", at: start.addingTimeInterval(86_400 + 1800))
        journal.sessions = [first, second]
        let lines = snapshot(journal, at: 2 * 86_400).historyText(count: 7).split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("30m / 2h"), String(lines[0]))
        XCTAssertTrue(lines[0].contains("ended early: Starting a new day"))
        XCTAssertTrue(lines[1].contains("1/1 tasks"))
        XCTAssertTrue(lines[1].contains("finished (+10m overtime)"), String(lines[1]))
        XCTAssertEqual(snapshot(journal, at: 0).historyText(count: 1).split(separator: "\n").count, 1)
    }
}

final class BackfillRangeTests: XCTestCase {
    private let calendar = Calendar.utc
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + ":00Z")! }
    private func resolve(_ range: String, now: String) throws -> [Date] {
        let r = try BackfillRange.resolve(range, now: date(now), calendar: calendar); return [r.start, r.end]
    }

    func testTimesMeanTheirMostRecentPastOccurrence() throws {
        XCTAssertEqual(try resolve("9:00-10:30", now: "2026-11-04T15:00"), [date("2026-11-04T09:00"), date("2026-11-04T10:30")])
        XCTAssertEqual(try resolve("16:00-17:30", now: "2026-11-04T15:00"), [date("2026-11-03T16:00"), date("2026-11-03T17:30")], "later today hasn't happened yet")
    }
    func testRangesRunPastMidnight() throws {
        XCTAssertEqual(try resolve("22:30-01:15", now: "2026-11-04T15:00"), [date("2026-11-03T22:30"), date("2026-11-04T01:15")])
        XCTAssertEqual(try resolve("23:00-00:20", now: "2026-11-04T00:40"), [date("2026-11-03T23:00"), date("2026-11-04T00:20")], "last night, just after midnight")
        XCTAssertEqual(try resolve("23:00-now", now: "2026-11-04T00:40"), [date("2026-11-03T23:00"), date("2026-11-04T00:40")])
        XCTAssertEqual(try resolve("6:20-now", now: "2026-11-04T07:40"), [date("2026-11-04T06:20"), date("2026-11-04T07:40")])
    }
    func testDatedRanges() throws {
        XCTAssertEqual(try resolve("2026-11-01T22:30-2026-11-02T01:15", now: "2026-11-04T15:00"), [date("2026-11-01T22:30"), date("2026-11-02T01:15")])
        XCTAssertEqual(try resolve("2026-11-01T22:30-01:15", now: "2026-11-04T15:00"), [date("2026-11-01T22:30"), date("2026-11-02T01:15")])
        XCTAssertEqual(try resolve("21:00-2026-11-02T01:15", now: "2026-11-04T15:00"), [date("2026-11-01T21:00"), date("2026-11-02T01:15")])
    }
    func testDatedStartToNowAndAFullDay() throws {
        XCTAssertEqual(try resolve("2026-11-03T22:30-now", now: "2026-11-04T15:00"), [date("2026-11-03T22:30"), date("2026-11-04T15:00")])
        XCTAssertEqual(try resolve("2026-11-01T09:00-2026-11-02T09:00", now: "2026-11-04T15:00"), [date("2026-11-01T09:00"), date("2026-11-02T09:00")])
        XCTAssertThrowsError(try resolve("2026-11-01T09:00-09:00", now: "2026-11-04T15:00"), "a whole day needs both dates")
    }
    func testTimesTheClocksSkipAreRefused() throws {
        // In New York the clocks went from 2:00 to 3:00 on 8 March 2026.
        let newYork = Calendar.calendar(in: "America/New_York")
        let now = try XCTUnwrap(newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        XCTAssertThrowsError(try BackfillRange.resolve("2:30-3:30", now: now, calendar: newYork)) {
            XCTAssertTrue(($0 as? UsageError)?.message.contains("the clocks went forward") == true, "\($0)")
        }
        XCTAssertThrowsError(try BackfillRange.resolve("1:00-2:15", now: now, calendar: newYork))
        let around = try BackfillRange.resolve("1:30-3:30", now: now, calendar: newYork)
        XCTAssertEqual(around.end.timeIntervalSince(around.start), 3600, "an hour of real time across the change")
        XCTAssertEqual(newYork.component(.hour, from: around.start), 1)
        XCTAssertEqual(newYork.component(.hour, from: around.end), 3)
    }
    func testBadRanges() {
        for range in ["9-10", "9:00", "25:00-26:00", "9:60-10:00", "now-9:00", "2026-02-31T09:00-10:00", "2026-11-05T09:00-10:00", "9:00-9:00"] {
            XCTAssertThrowsError(try resolve(range, now: "2026-11-04T15:00"), range)
        }
    }
    func testParse() throws {
        XCTAssertEqual(try parse(["backfill", "9:00-10:30"]), .backfill(range: "9:00-10:30"))
        XCTAssertEqual(try parse(["backfill", "--undo"]), .remote(.undoBackfill))
        XCTAssertThrowsError(try parse(["backfill"]))
        XCTAssertThrowsError(try parse(["backfill", "--undo", "9:00-10:00"]))
    }
}
