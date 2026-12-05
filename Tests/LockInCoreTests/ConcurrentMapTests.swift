import XCTest
@testable import LockInCore

private actor Gauge {
    var running = 0, peak = 0
    func enter() { running += 1; peak = max(peak, running) }
    func leave() { running -= 1 }
}

final class ConcurrentMapTests: XCTestCase {
    func testKeepsOrderAndStaysWithinLimit() async throws {
        let gauge = Gauge()
        let result = try await Array(0..<20).concurrentMap(limit: 3) { value in
            await gauge.enter()
            try await Task.sleep(nanoseconds: UInt64((20 - value) * 200_000))
            await gauge.leave()
            return value * 2
        }
        XCTAssertEqual(result, (0..<20).map { $0 * 2 })
        let peak = await gauge.peak
        XCTAssertEqual(peak, 3)
    }

    func testFirstErrorIsThrown() async {
        do {
            _ = try await Array(0..<5).concurrentMap(limit: 2) { value -> Int in
                if value == 3 { throw LockInError("boom") }
                return value
            }
            XCTFail("Expected error")
        } catch { XCTAssertEqual(error.localizedDescription, "boom") }
    }
}
