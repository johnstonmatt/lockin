import Foundation

/// Lock In's files, all in ~/.lockin:
/// - `settings.json`: profiles, the next session's plan and the app's bookkeeping (`SettingsFile`).
/// - `sessions/*.json`: one file per session (`SessionFile`). These are the record of your work.
///   A file is named after when its session started, in local time to the minute, e.g. `2026-11-04T09-00.json`.
///   The name is for people: sessions are identified by the `id` inside, so a renamed file still loads.
/// - `weeks/*.json`: one file per week (`WeekFile`), named like session files.
/// - `work-graph.json`: imported work and its relationships, which session tasks refer to (`WorkGraph`).
/// The app writes these; the `lockin` CLI only reads them.
public enum Storage {
    public static let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".lockin")

    public static func settingsFile(in directory: URL) -> URL { directory.appendingPathComponent("settings.json") }
    public static func sessionsDirectory(in directory: URL) -> URL { directory.appendingPathComponent("sessions", isDirectory: true) }
    public static func weeksDirectory(in directory: URL) -> URL { directory.appendingPathComponent("weeks", isDirectory: true) }
    public static func workGraphFile(in directory: URL) -> URL { directory.appendingPathComponent("work-graph.json") }

    /// Reads work-graph.json; nil if there isn't one yet. Like settings, an unreadable file throws rather than being
    /// replaced.
    public static func loadWorkGraph(from directory: URL) throws -> WorkGraph? {
        let url = workGraphFile(in: directory)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let graph = try FileFormat.decode(WorkGraph.self, from: Data(contentsOf: url), supported: FileFormat.workGraphVersion)
            var ids = Set<String>()
            for node in graph.nodes where !ids.insert(node.id).inserted { throw FileFormat.Problem.duplicateID(node.id) }
            return graph
        } catch { throw ReadError(file: url, underlying: error) }
    }

    public static func saveWorkGraph(_ graph: WorkGraph, in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileFormat.data(graph).write(to: workGraphFile(in: directory), options: .atomic)
    }

    /// Everything Lock In has saved.
    public struct Contents {
        public var preferences = SavedState()
        public var journal = JournalState()
        /// When the app last confirmed the open session was running; nil if there's no open session.
        public var checkpoint: Date?
        /// Session files that couldn't be read. They're left exactly as they are.
        public var skipped: [String] = []
        /// Where each session was read from, so changes are written back to the same file.
        public var sessionFiles: [UUID: URL] = [:]
        public var weekFiles: [UUID: URL] = [:]
        public init() {}
    }

    /// Reads ~/.lockin. Throws if settings can't be read, since saving over them would lose data;
    /// a session file that can't be read is skipped and reported instead. Nothing saved yet reads as a fresh start.
    public static func load(from directory: URL) throws -> Contents {
        var contents = Contents()
        let settings = settingsFile(in: directory)
        if FileManager.default.fileExists(atPath: settings.path) {
            do {
                let file = try FileFormat.decode(SettingsFile.self, from: Data(contentsOf: settings), supported: FileFormat.settingsVersion)
                contents.preferences = file.preferences
                contents.journal = file.journal
            } catch { throw ReadError(file: settings, underlying: error) }
        }
        var seen = Set<UUID>()
        for url in try jsonFiles(in: sessionsDirectory(in: directory)) {
            do {
                let session = try readSession(at: url)
                guard seen.insert(session.id).inserted else {
                    contents.skipped.append("\(url.lastPathComponent): another file has the same session id.")
                    continue
                }
                contents.journal.sessions.append(session.log)
                contents.sessionFiles[session.id] = url
                if session.endedAt == nil {
                    // A hand-edited file may have lost its checkpoint; when it was last written is the next best thing.
                    contents.checkpoint = session.checkpointAt ?? modified(url)
                }
            } catch {
                contents.skipped.append("\(url.lastPathComponent): \(describe(error))")
            }
        }
        contents.journal.sessions.sort { $0.startedAt < $1.startedAt }
        for url in try jsonFiles(in: weeksDirectory(in: directory)) {
            do {
                let week = try FileFormat.decode(WeekFile.self, from: Data(contentsOf: url), supported: FileFormat.weekVersion)
                guard seen.insert(week.id).inserted else {
                    contents.skipped.append("weeks/\(url.lastPathComponent): another file has the same id.")
                    continue
                }
                contents.journal.weeks.append(week.week)
                contents.weekFiles[week.id] = url
            } catch {
                contents.skipped.append("weeks/\(url.lastPathComponent): \(describe(error))")
            }
        }
        contents.journal.weeks.sort { $0.startedAt < $1.startedAt }
        return contents
    }

    /// The JSON files in `folder`, by name; none if it doesn't exist yet.
    private static func jsonFiles(in folder: URL) throws -> [URL] {
        let files: [URL]
        do { files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) }
        catch where isMissingFile(error) { files = [] }
        catch { throw ReadError(file: folder, underlying: error) }
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Reads one session file, e.g. to follow the open session without reading the whole history again.
    public static func readSession(at url: URL) throws -> SessionFile {
        let session = try FileFormat.decode(SessionFile.self, from: Data(contentsOf: url), supported: FileFormat.sessionVersion)
        // The schema requires one; the timeline code assumes it.
        guard !session.intervals.isEmpty else { throw Invalid(message: "a session needs at least one interval.") }
        return session
    }

    struct Invalid: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    public struct ReadError: LocalizedError {
        public let file: URL
        public let underlying: Error
        public var errorDescription: String? { "Couldn't read \(file.path): \(Storage.describe(underlying))" }
    }

    /// Decoding errors name the field that's wrong, not just "the data couldn't be read".
    static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        func path(_ context: DecodingError.Context) -> String {
            let keys = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
            return keys.isEmpty ? "" : " at \(keys.joined(separator: "."))"
        }
        switch error {
        case .keyNotFound(let key, let context): return "missing “\(key.stringValue)”\(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            return context.debugDescription + path(context)
        @unknown default: return error.localizedDescription
        }
    }

    private static func modified(_ url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    static func isMissingFile(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain
            && [CocoaError.fileNoSuchFile.rawValue, CocoaError.fileReadNoSuchFile.rawValue].contains(error.code)
    }
}
