import Foundation
import LockInCore

/// The sessions and imported work shown in the README screenshots, which `Scripts/readme-screenshots.zsh` captures
/// from the built app. Launched with LOCKIN_SAMPLE_DATA set to an empty directory, the app keeps this data there
/// instead of in ~/.lockin, on a stopped clock, and never blocks sites, answers the CLI or imports over the network.
enum SampleData {
    static let directory = ProcessInfo.processInfo.environment["LOCKIN_SAMPLE_DATA"].map {
        URL(fileURLWithPath: $0, isDirectory: true)
    }
    /// LOCKIN_SAMPLE_PAGE names the page to open on, such as "history".
    static let page = ProcessInfo.processInfo.environment["LOCKIN_SAMPLE_PAGE"].flatMap { name in
        Store.Page.allCases.first { $0.rawValue.lowercased() == name.lowercased() }
    }
    static let windowSize = CGSize(width: 1180, height: 960)

    @MainActor static func store(in directory: URL) -> Store {
        do {
            // Seeding a directory that already holds sessions would mix sample sessions into real ones.
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            guard contents.isEmpty else { throw LockInError("\(directory.path) is not empty") }
            return try seed(directory)
        } catch {
            fatalError("Couldn't create the sample data: \(error)")
        }
    }

    /// Moves from Focus to LOCKIN_SAMPLE_PAGE once the window is up, as a click in the sidebar would. A window that
    /// opens on a page with a text field gives that field the first focus, and the sidebar selection loses its colour.
    @MainActor static func openPage(on store: Store) async {
        guard directory != nil, let page else { return }
        try? await Task.sleep(for: .milliseconds(500))
        store.page = page
    }

    private final class Clock: @unchecked Sendable {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
    }

    @MainActor private static func seed(_ directory: URL) throws -> Store {
        let clock = Clock()
        let offline = WorkImporter(fetchLinear: { _ in throw LockInError("Sample data doesn't import") },
                                   enrichGitHub: { _ in throw LockInError("Sample data doesn't import") })
        let store = Store(directory: directory, runTimer: false, enforceBlocking: false, channel: nil, importer: offline,
                          clock: { clock.now })
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: clock.now)
        store.updateProfile { $0.websites = ["reddit.com", "youtube.com/shorts", "x.com", "news.ycombinator.com", "instagram.com"] }

        // A week of finished sessions for History.
        let week: [(days: Int, target: Double, worked: Double, pause: Double?)] = [
            (8, 5, 5.2, nil), (7, 6, 6.5, 0.75), (6, 4, 3.5, nil), (5, 6, 6.1, nil),
            (4, 5, 5.6, 0.5), (3, 2, 2.4, nil), (2, 6, 6.3, 1.0), (1, 5, 5.1, nil)
        ]
        for day in week {
            clock.now = calendar.date(byAdding: .day, value: -day.days, to: today)!.addingTimeInterval(9 * 3600)
            if calendar.component(.weekday, from: clock.now) == 2, store.week != nil { try store.endWeek(reason: "Short week") }
            store.journal.draft = [Todo(title: "Plan the week"), Todo(title: "Review open pull requests")]
            store.journal.hours = day.target
            try store.start()
            clock.advance(by: day.worked * 3600 / 2)
            try store.takeBreak()
            clock.advance(by: day.worked * 60)
            try store.resume()
            if let pause = day.pause {
                clock.advance(by: 3600)
                try store.pause(reason: "Lunch")
                clock.advance(by: pause * 3600)
                try store.resume()
                clock.advance(by: day.worked * 3600 / 2 - 3600)
            } else {
                clock.advance(by: day.worked * 3600 / 2)
            }
            if store.workLog?.targetReached(at: clock.now) == true { try store.finishSession() } else { try store.endSession(reason: "Picking this up tomorrow") }
            store.completeReview()
        }

        // Today's session, part-way through, with imported work.
        clock.now = today.addingTimeInterval(9.5 * 3600)
        store.journal.hours = 6
        store.journal.draft = [Todo(title: "Write the sync design notes")]
        _ = try store.applyWorkImport(work(), addToSession: true, targetSession: nil)
        try store.start()
        clock.advance(by: 95 * 60)
        try store.addEvent("Sync protocol PR merged")
        try store.takeBreak()
        clock.advance(by: 6 * 60)
        try store.resume()
        clock.advance(by: 72 * 60)
        store.tick()
        return store
    }

    /// A Linear project split into two issues, each implemented by a stack of pull requests.
    static func work() -> WorkImportResult {
        var nodes = [
            WorkNode(id: "root", kind: .linear, title: "Ship session sync", label: "ENG-200", status: "In progress"),
            WorkNode(id: "backend", kind: .linear, title: "Sync service", label: "ENG-201", status: "In progress"),
            WorkNode(id: "client", kind: .linear, title: "Desktop sync", label: "ENG-202", status: "Todo"),
            WorkNode(id: "a", kind: .pullRequest, title: "Define the sync protocol", label: "app#101", status: "Merged", resolved: true),
            WorkNode(id: "b", kind: .pullRequest, title: "Implement upload endpoint", label: "app#102", status: "Open"),
            WorkNode(id: "c", kind: .pullRequest, title: "Implement download endpoint", label: "app#103", status: "Open"),
            WorkNode(id: "d", kind: .pullRequest, title: "Connect the desktop client", label: "app#104", status: "Open"),
            WorkNode(id: "e", kind: .pullRequest, title: "Handle offline changes", label: "app#105", status: "Draft"),
            WorkNode(id: "f", kind: .pullRequest, title: "Enable sync in settings", label: "app#106", status: "Draft")
        ]
        nodes[4].readiness = PullRequestReadiness(checks: .success, reviewDecision: "APPROVED", mergeState: "CLEAN", isDraft: false, headOID: "b")
        nodes[5].readiness = PullRequestReadiness(checks: .failure, reviewDecision: "REVIEW_REQUIRED", mergeState: "BLOCKED", isDraft: false, headOID: "c")
        nodes[6].readiness = PullRequestReadiness(checks: .pending, reviewDecision: "REVIEW_REQUIRED", mergeState: "BLOCKED", isDraft: false, headOID: "d")
        nodes[7].readiness = PullRequestReadiness(checks: .success, reviewDecision: nil, mergeState: "DRAFT", isDraft: true, headOID: "e")
        nodes[8].readiness = PullRequestReadiness(checks: .pending, reviewDecision: nil, mergeState: "DRAFT", isDraft: true, headOID: "f")
        let edges = [
            WorkEdge(from: "root", to: "backend", kind: .contains, source: .linear),
            WorkEdge(from: "root", to: "client", kind: .contains, source: .linear)
        ] + ["a", "b", "c"].map { WorkEdge(from: "backend", to: $0, kind: .implements, source: .linear) }
          + ["d", "e", "f"].map { WorkEdge(from: "client", to: $0, kind: .implements, source: .linear) }
          + [("a", "b"), ("a", "c"), ("b", "d"), ("c", "e"), ("d", "f"), ("e", "f")].map {
              WorkEdge(from: $0.0, to: $0.1, kind: .depends, source: .stack)
          }
        let snapshot = WorkImport(id: "root", url: "", nodeIDs: nodes.map(\.id), edges: edges,
                                  refreshedAt: Date(timeIntervalSince1970: 1_800_000_000))
        return WorkImportResult(nodes: nodes, snapshot: snapshot)
    }
}
