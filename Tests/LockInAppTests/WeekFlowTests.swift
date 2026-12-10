import XCTest
import LockInCore
@testable import LockIn

final class WeekFlowTests: StoreTestCase {
    @MainActor func testTheFirstSessionStartsAWeekAndLaterOnesJoinIt() throws {
        let store = makeStore()
        store.plannedWeekHours = 32
        XCTAssertNil(store.week)
        try store.start(hours: 1)
        let week = try XCTUnwrap(store.week)
        XCTAssertEqual(week.startedAt, store.workLog?.startedAt)
        XCTAssertEqual(week.targetSeconds, 32 * 3600)
        advance(store, by: 3600)
        try store.finishSession()
        store.completeReview()
        try store.start(hours: 1)
        XCTAssertEqual(store.journal.weeks.count, 1, "a second session joins the week")
        advance(store, by: 1800)
        XCTAssertEqual(store.weekWorked, 1.5 * 3600)
        XCTAssertEqual(makeStore().week, store.week, "the week is saved")
    }

    @MainActor func testEndingTheWeek() throws {
        let store = startedStore(hours: 1)
        store.plannedWeekHours = 2
        XCTAssertEqual(store.week?.targetSeconds, 40 * 3600, "the target applies from the next week")
        advance(store, by: 3600)
        XCTAssertThrowsError(try store.endWeek(reason: "Done"), "the session must end first")
        try store.finishSession()
        store.completeReview()
        XCTAssertThrowsError(try store.endWeek(), "before the target, a reason is needed")
        try store.endWeek(reason: "Sick")
        XCTAssertNil(store.week)
        XCTAssertEqual(store.journal.weeks.last?.endReason, "Sick")
        XCTAssertThrowsError(try store.endWeek(reason: "Again"))
        try store.start(hours: 1)
        XCTAssertEqual(store.journal.weeks.count, 2)
        XCTAssertEqual(store.week?.targetSeconds, 2 * 3600)
    }

    @MainActor func testDaysOffLowerTheTargetUntilItIsReached() throws {
        let store = makeStore()
        store.plannedWeekHours = 5
        try store.start(hours: 1)
        try store.takeDayOff(2, reason: "Holiday")
        try store.takeDayOff(3, reason: "Holiday")
        try store.takeDayOff(4, reason: "Long weekend")
        XCTAssertEqual(store.week?.effectiveTarget, 2 * 3600)
        advance(store, by: 2 * 3600)
        XCTAssertTrue(store.weekTargetReached)
        try store.cancelDayOff(4)
        XCTAssertFalse(store.weekTargetReached)
        XCTAssertEqual(store.weekProgressText, "2h of 3h · 1h left")
        try store.finishSession()
        store.completeReview()
        XCTAssertThrowsError(try store.endWeek())
        try store.takeDayOff(5, reason: "Long weekend")
        try store.endWeek()
        XCTAssertNil(store.journal.weeks.last?.endReason)
        XCTAssertThrowsError(try store.takeDayOff(1, reason: "No week"))
    }
}
