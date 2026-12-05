import Foundation
import LockInCore

// The UI can dismiss after starting work; command callers await this operation’s own result.
enum WorkOperation {
    case saved(String)
    case importing(Task<String, Error>)

    var value: String {
        get async throws {
            switch self {
            case .saved(let message): return message
            case .importing(let task): return try await task.value
            }
        }
    }
}

extension Store {
    @discardableResult
    func importWork(_ input: String, addToSession: Bool = true, using importer: WorkImporter? = nil) throws -> WorkOperation {
        guard !workImporting, workGraphWritable else { throw LockInError("Work can't be imported right now. Try again shortly.") }
        let targetSession = workLog?.id
        workImportMessage = "Loading work and dependencies…"
        let task = Task<String, Error> { [weak self] in
            guard let self else { throw CancellationError() }
            defer { self.workImportTask = nil }
            do {
                let result = try await (importer ?? self.importer).fetch(input, preserving: Set(self.workGraph.imports.map(\.id)))
                let message = try self.applyWorkImport(result, addToSession: addToSession, targetSession: targetSession)
                self.workImportMessage = message
                return message
            } catch {
                let failure = error is CancellationError
                    ? LockInError("Import canceled. Saved work is unchanged.")
                    : LockInError(error.localizedDescription)
                self.workImportMessage = failure.localizedDescription
                throw failure
            }
        }
        workImportTask = task
        return .importing(task)
    }

    func refreshWork(_ input: String, addToSession: Bool = false) {
        do { try importWork(input, addToSession: addToSession) }
        catch { workImportMessage = error.localizedDescription }
    }

    /// Imports holding work in the session: what the Refresh menu lists and Refresh All refreshes.
    var sessionImports: [WorkImport] {
        let ids = sessionWorkIDs
        return workGraph.imports.filter { !ids.isDisjoint(with: $0.nodeIDs) }
    }

    /// Refreshes the session's imports one after another, saving each as it finishes. A failed import keeps its saved
    /// graph and the rest carry on; a rate limit or a cancel stops the run, since later requests would fail the same way.
    @discardableResult
    func refreshAllWork(using importer: WorkImporter?) throws -> WorkOperation {
        let imports = sessionImports
        guard !workImporting, workGraphWritable, !imports.isEmpty else { throw LockInError("Work can't be refreshed right now. Try again shortly.") }
        workImportMessage = "Refreshing work…"
        let task = Task<String, Error> { [weak self] in
            guard let self else { throw CancellationError() }
            defer { self.workImportTask = nil }
            let message = await GitHubToken.$shared.withValue(GitHubToken()) { await self.refresh(imports, using: importer) }
            self.workImportMessage = message
            return message
        }
        workImportTask = task
        return .importing(task)
    }

    func refreshAllWork() {
        do { try refreshAllWork(using: nil) }
        catch { workImportMessage = error.localizedDescription }
    }

    private func refresh(_ imports: [WorkImport], using importer: WorkImporter?) async -> String {
        var refreshed = 0, notes: [String] = [], stopped: String?
        for (index, imported) in imports.enumerated() {
            let name = workGraph.nodes.first { $0.id == imported.id }?.label ?? imported.url
            workImportMessage = "Refreshing \(index + 1) of \(imports.count) · \(name)…"
            do {
                let result = try await (importer ?? self.importer).fetch(imported.url, preserving: Set(workGraph.imports.map(\.id)))
                let applied = try applyWorkImport(result, addToSession: false, targetSession: nil)
                refreshed += 1
                if !result.snapshot.warnings.isEmpty { notes.append("\(name): \(applied)") }
            } catch let error as RateLimitedError {
                stopped = error.localizedDescription
                break
            } catch {
                if error is CancellationError || Task.isCancelled { stopped = "Canceled; refreshed work is saved."; break }
                notes.append("\(name): \(error.localizedDescription)")
            }
        }
        let summary = "Refreshed \(refreshed) of \(imports.count)." + (stopped.map { " " + $0 } ?? "")
        return ([summary] + notes).joined(separator: "\n")
    }

    @discardableResult
    func applyWorkImport(_ result: WorkImportResult, addToSession: Bool, targetSession: UUID?) throws -> String {
        let addsToSession = addToSession && workLog?.id == targetSession && canPlanWork
        var candidate = workGraph
        candidate.merge(result)
        if addsToSession { try checkNotIncluded(result.snapshot.id, in: candidate) }
        try saveWorkGraph(candidate)
        if addsToSession {
            do { try saveWorkSelection(result.nodes.filter { $0.id == result.snapshot.id }) }
            catch { throw LockInError("Graph saved, but session tasks couldn't be saved. Add the saved work again to retry.") }
        }
        do { try normalizeSessionEntries() }
        catch { throw LockInError("Graph saved, but session tasks couldn't be saved. Refresh the work to retry.") }
        if addToSession && !addsToSession {
            throw LockInError("Graph saved. The session changed during import; add its URL again to include it.")
        }
        return result.snapshot.warnings.isEmpty
            ? "Imported \(result.nodes.count) work items."
            : result.snapshot.warnings.joined(separator: "\n")
    }
}
