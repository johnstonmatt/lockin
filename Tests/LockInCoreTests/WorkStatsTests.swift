import XCTest
@testable import LockInCore
import LockInTestSupport

final class WorkStatsTests: XCTestCase {
    var calendar: Calendar = {
        var calendar = Calendar.utc
        calendar.firstWeekday = 2
        return calendar
    }()
    /// Wednesday 2026-10-28 00:00 UTC.
    let wednesday = Date(timeIntervalSince1970: 1_793_145_600)
    func at(_ hours: Double, day: Int = 0) -> Date { wednesday.addingTimeInterval(Double(day) * 86_400 + hours * 3600) }

    func log(_ intervals: [(WorkPhase, Double, Double?)], day: Int = 0, target: Double = 4) -> WorkLog {
        var log = WorkLog(todos: [], targetSeconds: target * 3600, now: at(intervals[0].1, day: day))
        log.intervals = intervals.map { WorkInterval(kind: $0.0, start: at($0.1, day: day), end: $0.2.map { at($0, day: day) }) }
        if let end = intervals.last?.2 { log.endedAt = at(end, day: day); log.finishedNaturally = true }
        return log
    }

    func testOvertimeCountsAsWorkedTime() {
        let sessions = [log([(.work, 9, 10), (.overtime, 10, 11.5)], target: 1)]
        let stats = WorkStats(sessions: sessions, now: at(12), calendar: calendar)
        let day = stats.day(containing: at(10))
        XCTAssertEqual(stats.totals(in: day)[.work], 3600)
        XCTAssertEqual(stats.totals(in: day)[.overtime], 5400)
        XCTAssertEqual(stats.totals(in: day).worked, 9000)
        XCTAssertEqual(stats.daysWorked(in: day), 1)
        XCTAssertEqual(stats.rhythm(in: day).reduce(0) { $0 + $1.seconds }, 9000)
    }
    func testTotalsClipToRangeAndCountOpenIntervalsUntilNow() {
        let sessions = [log([(.work, 9, 11), (.break, 11, 11.25), (.pause, 11.25, 11.5), (.work, 11.5, nil)])]
        let stats = WorkStats(sessions: sessions, now: at(12), calendar: calendar)
        let totals = stats.totals(in: stats.day(containing: at(10)))
        XCTAssertEqual(totals[.work], 2.5 * 3600)
        XCTAssertEqual(totals[.break], 900)
        XCTAssertEqual(totals[.pause], 900)
    }

    func testWorkAcrossMidnightIsSplitBetweenDays() {
        let stats = WorkStats(sessions: [log([(.work, 23, 25)])], now: at(30), calendar: calendar)
        XCTAssertEqual(stats.totals(in: stats.day(containing: at(12)))[.work], 3600)
        XCTAssertEqual(stats.totals(in: stats.day(containing: at(12, day: 1)))[.work], 3600)
        XCTAssertEqual(stats.daysWorked(in: stats.range(.week)), 2)
    }

    func testWeekBucketsStartOnFirstWeekdayAndAttributeTargetToStartDay() {
        let sessions = [log([(.work, 9, 12)], target: 3), log([(.work, 9, 10)], day: 1, target: 2)]
        let stats = WorkStats(sessions: sessions, now: at(18, day: 1), calendar: calendar)
        let buckets = stats.buckets(.week, in: stats.range(.week))
        XCTAssertEqual(buckets.count, 7)
        XCTAssertEqual(calendar.component(.weekday, from: buckets[0].start), 2)
        XCTAssertEqual(buckets[2].totals[.work], 3 * 3600)
        XCTAssertEqual(buckets[2].target, 3 * 3600)
        XCTAssertEqual(buckets[3].target, 2 * 3600)
        XCTAssertEqual(stats.buckets(.year, in: stats.range(.year)).count, 12)
    }

    func testBucketsChartEachSessionOnTheDayItStarted() {
        // 20:00–05:00 with a 8h target: an hour of overtime after midnight, charted with the target it went past.
        let overnight = log([(.work, 20, 28), (.overtime, 28, 29)], target: 8)
        let stats = WorkStats(sessions: [overnight], now: at(12, day: 1), calendar: calendar)
        let buckets = stats.buckets(.week, in: stats.range(.week))
        XCTAssertEqual(buckets[2].totals[.work], 8 * 3600)
        XCTAssertEqual(buckets[2].totals[.overtime], 3600)
        XCTAssertEqual(buckets[2].target, 8 * 3600)
        XCTAssertEqual(buckets[3].totals.worked, 0)
        XCTAssertEqual(stats.totals(in: stats.day(containing: at(12, day: 1))).worked, 5 * 3600, "day totals still split at midnight")
    }

    func testSessionsEndedEarlyPlanOnlyTheWorkTheyGot() {
        var early = log([(.work, 9, 9.5), (.pause, 9.5, 10)], target: 8)
        early.finishedNaturally = false; early.endReason = "Starting a new day"
        let finished = log([(.work, 11, 13)], target: 2)
        var open = log([(.work, 14, nil)], target: 3)
        open.endedAt = nil
        let stats = WorkStats(sessions: [early, finished, open], now: at(15), calendar: calendar)
        XCTAssertEqual(stats.planned(early), 1800)
        XCTAssertEqual(stats.target(in: stats.day(containing: at(9))), 1800 + 2 * 3600 + 3 * 3600)
    }

    func testWeeksRunMondayToSundayWhateverTheLocale() {
        XCTAssertEqual(WorkStats(sessions: [], now: wednesday).calendar.firstWeekday, 2)
        XCTAssertEqual(WorkStats(sessions: [], now: wednesday).orderedWeekdays.last, 1)
    }

    func testRhythmSplitsWorkAtHourBoundaries() {
        let stats = WorkStats(sessions: [log([(.work, 9.5, 11.25), (.pause, 11.25, 12)])], now: at(13), calendar: calendar)
        let cells = Dictionary(uniqueKeysWithValues: stats.rhythm(in: stats.range(.week)).map { ($0.id, $0.seconds) })
        let wednesdayIndex = 4 * 24
        XCTAssertEqual(cells[wednesdayIndex + 9], 1800)
        XCTAssertEqual(cells[wednesdayIndex + 10], 3600)
        XCTAssertEqual(cells[wednesdayIndex + 11], 900)
        XCTAssertEqual(stats.orderedWeekdays.first, 2)
    }

    func testPreviousPeriodIsComparedAtTheSameElapsedPoint() {
        let sessions = [log([(.work, 9, 12)], day: -7), log([(.work, 13, 17)], day: -7), log([(.work, 9, 11)])]
        let stats = WorkStats(sessions: sessions, now: at(12), calendar: calendar)
        XCTAssertEqual(stats.previousWork(.week), 3 * 3600)
        XCTAssertEqual(stats.longestStretch(in: stats.range(.week, offset: -1)), 4 * 3600)
    }

    func testFormat() {
        XCTAssertEqual(WorkStats.format(0), "0m")
        XCTAssertEqual(WorkStats.format(45 * 60), "45m")
        XCTAssertEqual(WorkStats.format(3 * 3600), "3h")
        XCTAssertEqual(WorkStats.format(3.5 * 3600 + 20), "3h 30m")
    }

    func testEventsWithinARange() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var first = WorkLog(todos: [], targetSeconds: 3600, now: start)
        _ = first.addEvent("Late", at: start.addingTimeInterval(7200))
        _ = first.addEvent("Early", at: start.addingTimeInterval(60))
        var second = WorkLog(todos: [], targetSeconds: 3600, now: start.addingTimeInterval(86_400))
        _ = second.addEvent("Next day", at: start.addingTimeInterval(86_500))
        let stats = WorkStats(sessions: [first, second], now: start.addingTimeInterval(90_000))
        XCTAssertEqual(stats.events(in: DateInterval(start: start, duration: 86_400)).map(\.text), ["Early", "Late"], "in time order")
        XCTAssertEqual(stats.events(in: DateInterval(start: start, duration: 3600)).map(\.text), ["Early"])
    }
}

final class WorkWeekTests: XCTestCase {
    let monday = Date(timeIntervalSince1970: 1_793_059_200) // 2026-10-27 00:00 UTC
    func at(_ hours: Double) -> Date { monday.addingTimeInterval(hours * 3600) }
    func session(_ start: Double, _ end: Double?, kind: WorkPhase = .work) -> WorkLog {
        var log = WorkLog(todos: [], targetSeconds: 8 * 3600, now: at(start))
        log.intervals = [WorkInterval(kind: kind, start: at(start), end: end.map(at))]
        return log
    }

    func testWorkCountsBetweenTheWeeksStartAndEndWhicheverSessionItIsIn() {
        var week = WorkWeek(targetSeconds: 40 * 3600, now: at(10))
        let sessions = [session(8, 12), session(13, 14, kind: .overtime), session(20, 30), session(1, 2, kind: .pause)]
        XCTAssertEqual(week.worked(in: sessions, at: at(25)), (2 + 1 + 5) * 3600)
        week.endedAt = at(22)
        XCTAssertEqual(week.worked(in: sessions, at: at(40)), (2 + 1 + 2) * 3600)
    }

    func testEachDayOffTakesAFifthOfTheTarget() throws {
        var week = WorkWeek(targetSeconds: 40 * 3600, now: at(0))
        try week.takeDayOff(5, reason: "Long weekend")
        try week.takeDayOff(2, reason: " Holiday ")
        XCTAssertEqual(week.effectiveTarget, 24 * 3600)
        XCTAssertEqual(week.daysOff.map(\.day), [2, 5])
        XCTAssertEqual(week.daysOff[0].reason, "Holiday")
        XCTAssertThrowsError(try week.takeDayOff(2, reason: "Again"))
        XCTAssertThrowsError(try week.takeDayOff(6, reason: "Saturday"))
        XCTAssertThrowsError(try week.takeDayOff(3, reason: " "))
        try week.cancelDayOff(5)
        XCTAssertEqual(week.effectiveTarget, 32 * 3600)
        XCTAssertThrowsError(try week.cancelDayOff(5))
        XCTAssertEqual(WorkWeek.weekdayName(of: 2), Calendar(identifier: .gregorian).shortWeekdaySymbols[2])
    }

    func testEndingBeforeTheTargetNeedsAReason() throws {
        var week = WorkWeek(targetSeconds: 2 * 3600, now: at(0))
        let sessions = [session(1, 2)]
        XCTAssertThrowsError(try week.end(at: at(3), reason: nil, sessions: sessions))
        XCTAssertThrowsError(try week.end(at: at(3), reason: "  ", sessions: sessions))
        try week.end(at: at(3), reason: "Sick", sessions: sessions)
        XCTAssertEqual(week.endReason, "Sick")
        XCTAssertThrowsError(try week.end(at: at(4), reason: "Again", sessions: sessions))
        XCTAssertThrowsError(try week.takeDayOff(1, reason: "Too late"))

        var reached = WorkWeek(targetSeconds: 3600, now: at(0))
        try reached.end(at: at(3), reason: nil, sessions: sessions)
        XCTAssertNil(reached.endReason)
        XCTAssertEqual(reached.endedAt, at(3))
    }
}
