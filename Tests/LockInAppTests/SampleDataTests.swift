import XCTest
import LockInCore
@testable import LockIn

/// The README screenshots are captured from the app opened on this data, so it has to keep building as the session
/// rules change.
final class SampleDataTests: StoreTestCase {
    @MainActor func testSampleDataHasAWeekOfHistoryAndARunningSession() {
        let store = SampleData.store(in: directory)
        XCTAssertEqual(store.journal.sessions.filter { $0.endedAt != nil }.count, 8)
        XCTAssertNotNil(store.workLog)
        XCTAssertTrue(store.active)
        XCTAssertEqual(store.profile.websites.count, 5)
    }
}
