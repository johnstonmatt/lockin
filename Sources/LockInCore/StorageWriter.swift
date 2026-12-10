import Foundation

/// Writes ~/.lockin, touching only what changed: a finished session's file is written once, and the open
/// session's on every checkpoint. Files it didn't write, such as ones that couldn't be read, are never touched.
public final class StorageWriter {
    public let directory: URL
    /// Each session as last written (or read), so unchanged sessions are skipped.
    private var written: [UUID: WorkLog]
    private var writtenWeeks: [UUID: WorkWeek]
    private var writtenSettings: SettingsFile?
    /// Session and week files by id. Ids are unique across both.
    private var files: [UUID: URL]
    private let names: DateFormatter

    /// `contents` is what was read, which is already on disk. `timeZone` is for naming new session files.
    public init(directory: URL, contents: Storage.Contents = Storage.Contents(), timeZone: TimeZone = .current) {
        self.directory = directory
        written = Dictionary(contents.journal.sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        writtenWeeks = Dictionary(contents.journal.weeks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        writtenSettings = SettingsFile(preferences: contents.preferences, journal: contents.journal)
        files = contents.sessionFiles.merging(contents.weekFiles) { first, _ in first }
        names = DateFormatter()
        names.locale = Locale(identifier: "en_US_POSIX")
        names.timeZone = timeZone
        // Hyphens, not colons: Finder shows a colon in a file name as a slash.
        names.dateFormat = "yyyy-MM-dd'T'HH-mm"
    }

    /// The file a session is saved in, once it has been written or read.
    public func file(for id: UUID) -> URL? { files[id] }

    /// Session files first, then weeks, then settings: if writing stops partway, the sessions are the more important
    /// record, and everything settings refers to already exists.
    public func write(preferences: SavedState, journal: JournalState, checkpoint: Date) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: Storage.sessionsDirectory(in: directory), withIntermediateDirectories: true)
        for log in journal.sessions where log.endedAt == nil || written[log.id] != log {
            let url = files[log.id] ?? newFile(startedAt: log.startedAt, in: Storage.sessionsDirectory(in: directory))
            try FileFormat.data(SessionFile(log, checkpoint: checkpoint)).write(to: url, options: .atomic)
            written[log.id] = log; files[log.id] = url
        }
        // Sessions removed from the journal, e.g. by undoing a backfill. Only files this writer knows are removed.
        let current = Set(journal.sessions.map(\.id))
        for id in written.keys where !current.contains(id) {
            if let url = files[id] {
                do { try manager.removeItem(at: url) }
                catch where Storage.isMissingFile(error) { }
            }
            written[id] = nil; files[id] = nil
        }
        for week in journal.weeks where writtenWeeks[week.id] != week {
            try manager.createDirectory(at: Storage.weeksDirectory(in: directory), withIntermediateDirectories: true)
            let url = files[week.id] ?? newFile(startedAt: week.startedAt, in: Storage.weeksDirectory(in: directory))
            try FileFormat.data(WeekFile(week)).write(to: url, options: .atomic)
            writtenWeeks[week.id] = week; files[week.id] = url
        }
        let settings = SettingsFile(preferences: preferences, journal: journal)
        guard settings != writtenSettings || !manager.fileExists(atPath: Storage.settingsFile(in: directory).path) else { return }
        try FileFormat.data(settings).write(to: Storage.settingsFile(in: directory), options: .atomic)
        writtenSettings = settings
    }

    /// Named after the start, e.g. `2026-11-04T09-00.json`; a second session started the same minute is
    /// `2026-11-04T09-00.2.json`. The name is never changed afterwards, even if a backfill moves the start.
    private func newFile(startedAt: Date, in folder: URL) -> URL {
        let base = names.string(from: startedAt)
        let taken = Set(files.values.filter { $0.deletingLastPathComponent().lastPathComponent == folder.lastPathComponent }.map(\.lastPathComponent))
        var number = 1
        while true {
            let name = number == 1 ? "\(base).json" : "\(base).\(number).json"
            let url = folder.appendingPathComponent(name)
            if !taken.contains(name) && !FileManager.default.fileExists(atPath: url.path) { return url }
            number += 1
        }
    }
}
