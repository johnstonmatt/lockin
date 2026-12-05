import XCTest
import SwiftUI
import AppKit
import LockInCore
@testable import LockIn
import LockInTestSupport

/// Renders the README's screenshots from sample data, so no real sessions or imported work appear in them.
/// Run `Scripts/readme-screenshots.zsh` from a terminal with Screen Recording permission.
final class ReadmeScreenshotTests: StoreTestCase {
    private static let size = NSSize(width: 1180, height: 960)

    @MainActor func testRenderReadmeScreenshots() throws {
        guard let output = ProcessInfo.processInfo.environment["LOCKIN_README_SCREENSHOTS"] else {
            throw XCTSkip("Set LOCKIN_README_SCREENSHOTS to a directory to render the README screenshots.")
        }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: clock.now)
        let store = makeStore()
        store.updateProfile { $0.websites = ["reddit.com", "youtube.com/shorts", "x.com", "news.ycombinator.com", "instagram.com"] }

        // A week of finished sessions for History.
        let week: [(days: Int, target: Double, worked: Double, pause: Double?)] = [
            (8, 5, 5.2, nil), (7, 6, 6.5, 0.75), (6, 4, 3.5, nil), (5, 6, 6.1, nil),
            (4, 5, 5.6, 0.5), (3, 2, 2.4, nil), (2, 6, 6.3, 1.0), (1, 5, 5.1, nil)
        ]
        for day in week {
            clock.now = calendar.date(byAdding: .day, value: -day.days, to: today)!.addingTimeInterval(9 * 3600)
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
        _ = try store.applyWorkImport(Self.work(), addToSession: true, targetSession: nil)
        try store.start()
        clock.advance(by: 95 * 60)
        try store.addEvent("Sync protocol PR merged")
        try store.takeBreak()
        clock.advance(by: 6 * 60)
        try store.resume()
        clock.advance(by: 72 * 60)
        store.tick()


        let suite = "lockin-readme-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for (page, name) in [(Store.Page.focus, "focus"), (.history, "history"), (.distractions, "distractions")] {
            store.page = page
            try render(MainView(), store: store, preferences: preferences, to: directory.appendingPathComponent("\(name).png"))
        }
        store.page = .work
        for mode in WorkViewMode.allCases {
            preferences.set(mode.rawValue, forKey: "workViewMode")
            try render(MainView(), store: store, preferences: preferences, to: directory.appendingPathComponent("work-\(mode.rawValue.lowercased()).png"))
        }
    }

    /// Shows the page in a key, on-screen dark-mode window and captures it without its shadow.
    @MainActor private func render<V: View>(_ root: V, store: Store, preferences: UserDefaults, to url: URL) throws {
        let controller = NSHostingController(rootView: root.defaultAppStorage(preferences).environmentObject(store))
        let window = ActiveWindow(contentRect: NSRect(origin: NSPoint(x: 80, y: 80), size: Self.size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        // Sized before it's attached: the graph fits itself to the viewport it first appears in.
        controller.sizingOptions = []
        controller.view.frame = NSRect(origin: .zero, size: Self.size)
        window.contentViewController = controller
        NSApplication.shared.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        // Leaving the page and returning makes it appear again in the settled window, where the graph fits itself.
        let page = store.page
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        store.page = page == .history ? .focus : .history
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        store.page = page
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        // The window server draws the sidebar material and selection; caching the view's own drawing does not.
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), url.path]
        try capture.run()
        capture.waitUntilExit()
        XCTAssertEqual(capture.terminationStatus, 0, "screencapture needs Screen Recording permission for the app running the tests")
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
        return WorkImportResult(nodes: nodes, snapshot: .fixture(id: "root", nodeIDs: nodes.map(\.id), edges: edges))
    }
}

/// A test runner can't take focus from the terminal that launched it, so this window draws as the active one:
/// coloured traffic lights, an emphasized sidebar selection and tinted controls, as people see the app in use.
private final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    @objc(_hasActiveAppearance) func hasActiveAppearance() -> Bool { true }
    @objc(_hasActiveAppearanceIgnoringKeyFocus) func hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    @objc(_hasKeyAppearance) func hasKeyAppearance() -> Bool { true }
    @objc(_hasMainAppearance) func hasMainAppearance() -> Bool { true }
}
