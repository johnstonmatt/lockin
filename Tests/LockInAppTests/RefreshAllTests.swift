import XCTest
@testable import LockIn
import LockInCore
import LockInTestSupport

final class RefreshAllTests: StoreTestCase {
    private func issue(_ key: String, title: String = "Issue") -> WorkImportResult {
        let node = WorkNode(id: "linear:\(key)", kind: .linear, title: title, url: key, label: key)
        return WorkImportResult(nodes: [node], snapshot: .fixture(id: node.id, url: key, nodeIDs: [node.id], edges: []))
    }

    /// A store whose session holds ENG-1, ENG-2 and ENG-3, each from its own import, plus an import outside the session.
    @MainActor private func storeWithImports() async throws -> Store {
        let store = makeStore()
        for key in ["ENG-1", "ENG-2", "ENG-3"] {
            _ = try await store.importWork(key, using: .returning(issue(key))).value
        }
        _ = try await store.importWork("ENG-9", addToSession: false, using: .returning(issue("ENG-9"))).value
        XCTAssertEqual(store.sessionImports.map(\.id), ["linear:ENG-1", "linear:ENG-2", "linear:ENG-3"])
        return store
    }

    private actor Calls { var inputs: [String] = []; func add(_ input: String) { inputs.append(input) } }

    @MainActor func testRefreshesEachSessionImportAndCarriesOnPastAFailure() async throws {
        let store = try await storeWithImports()
        let calls = Calls()
        let importer = WorkImporter(fetchLinear: { input in
            await calls.add(input)
            if input == "ENG-2" { throw LockInError("Linear couldn't find this issue or you don't have access to it.") }
            return self.issue(input, title: "Renamed \(input)")
        }, enrichGitHub: { $0 })
        let message = try await store.refreshAllWork(using: importer).value
        let inputs = await calls.inputs
        XCTAssertEqual(inputs, ["ENG-1", "ENG-2", "ENG-3"], "only the session's imports, in order")
        XCTAssertTrue(message.hasPrefix("Refreshed 2 of 3."), message)
        XCTAssertTrue(message.contains("ENG-2: Linear couldn't find this issue"), message)
        let titles = Dictionary(uniqueKeysWithValues: store.workGraph.nodes.map { ($0.id, $0.title) })
        XCTAssertEqual(titles["linear:ENG-1"], "Renamed ENG-1")
        XCTAssertEqual(titles["linear:ENG-2"], "Issue", "a failed refresh keeps the saved import")
        XCTAssertEqual(titles["linear:ENG-3"], "Renamed ENG-3")
        XCTAssertEqual(titles["linear:ENG-9"], "Issue", "imports outside the session are left alone")
        XCTAssertFalse(store.workImporting)
        XCTAssertEqual(store.workImportMessage, message)
    }

    @MainActor func testRateLimitStopsTheRun() async throws {
        let store = try await storeWithImports()
        let calls = Calls()
        let importer = WorkImporter(fetchLinear: { input in
            await calls.add(input)
            if input == "ENG-2" { throw RateLimitedError(service: "Linear") }
            return self.issue(input, title: "Renamed \(input)")
        }, enrichGitHub: { $0 })
        let message = try await store.refreshAllWork(using: importer).value
        let inputs = await calls.inputs
        XCTAssertEqual(inputs, ["ENG-1", "ENG-2"])
        XCTAssertEqual(message, "Refreshed 1 of 3. Linear is rate limiting requests. Wait before refreshing.")
    }

    @MainActor func testRefusedWhileAnImportRuns() async throws {
        let store = try await storeWithImports()
        let operation = try store.importWork("ENG-1", using: .returning(issue("ENG-1")))
        XCTAssertThrowsError(try store.refreshAllWork(using: .returning(issue("ENG-1"))))
        _ = try await operation.value
    }
}
