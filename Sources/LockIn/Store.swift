import AppKit
import SwiftUI
import LockInCore

@MainActor final class Store: ObservableObject {
    @Published var state = SavedState()
    @Published var now = Date()
    @Published var message: String?
    @Published var unlockedProfiles: Set<UUID> = []
    @Published var page: Page = .focus
    @Published var lockSession = false
    @Published var journal = JournalState()
    @Published var workGraph = WorkGraph()
    var workImporting: Bool { workImportTask != nil }
    @Published var workImportMessage: String?
    var workGraphWritable = true
    @Published var workImportTask: Task<String, Error>?
    @Published var showPause = false
    @Published var showEndSession = false
    @Published var showReview = false
    @Published var showDayOff = false
    @Published var showEndWeek = false
    /// False when saved data couldn't be read: saving over it would lose it, so nothing is saved until it's fixed.
    private var writable = true
    private var lastCheckpoint = Date.distantPast
    let directory: URL
    private let writer: StorageWriter
    /// Replaceable so tests can exercise update handling without quitting the test runner.
    var terminate: () -> Void = { NSApp?.terminate(nil) }
    private let enforceBlocking: Bool
    var workLog: WorkLog? { journal.openSession }
    /// Work can be added during a session, or to the plan once the last session is reviewed:
    /// saving the review replaces the plan, so earlier changes would be lost.
    var canPlanWork: Bool { workLog != nil || journal.pendingReviewID == nil }
    static let reviewFirstMessage = "Review your last session in Lock In before planning the next one."
    static let hardcoreQuitMessage = "Hardcore Mode is active. Lock In can quit or update once this session reaches its target."
    var reviewIndex: Int? { journal.sessions.firstIndex { $0.id == journal.pendingReviewID } }
    let blocker = Blocker()
    private var timer: Timer?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    /// The pause the Mac's sleep started and the phase it interrupted, so waking can pick up where sleep left off.
    private var sleepPause: (id: UUID, phase: WorkPhase)?
    private var remoteControl: RemoteControl?
    enum Page: String, CaseIterable, Identifiable {
        case focus = "Focus", work = "Work", distractions = "Distractions", history = "History", settings = "Settings"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .work: return "point.3.connected.trianglepath.dotted"
            case .focus: return "scope"
            case .distractions: return "hand.raised"
            case .history: return "chart.bar.xaxis"
            case .settings: return "slider.horizontal.3"
            }
        }
    }
    /// Reads Linear and GitHub for `addWork` and `importWork` unless a call passes its own importer.
    let importer: WorkImporter
    /// The time, replaceable so tests don't depend on how long they take.
    let clock: () -> Date
    /// `directory` is ~/.lockin in the app and a temporary directory in tests. `channel` is where `lockin` CLI
    /// commands arrive: `.app` in the app; tests pass nil, or a channel of their own, so they never answer the real
    /// CLI and the real app never answers them. Neither has a default, so a test can't reach the real ones by omission.
    init(directory: URL, runTimer: Bool = true, enforceBlocking: Bool = true, channel: RemoteChannel?,
         importer: WorkImporter = WorkConnections.importer, clock: @escaping () -> Date = Date.init) {
        self.directory = directory
        self.importer = importer
        self.clock = clock
        now = clock()
        self.enforceBlocking = enforceBlocking
        var contents: Storage.Contents?
        do { contents = try Storage.load(from: directory) }
        catch { writable = false; message = "\(error.localizedDescription)\n\nLock In won't save anything until this is fixed, so the file is left as it is." }
        writer = StorageWriter(directory: directory, contents: contents ?? Storage.Contents())
        if let contents {
            state = contents.preferences; journal = contents.journal
            if !contents.skipped.isEmpty {
                message = "Some session or week files couldn't be read. They're left as they are and don't appear in History:\n" + contents.skipped.joined(separator: "\n")
            }
        }
        loadWorkGraph()
        if state.profiles.isEmpty { state.profiles = [Profile()] }
        if !state.profiles.contains(where: { $0.id == state.selectedProfileID }) { state.selectedProfileID = state.profiles[0].id }
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pauseForSleep() }
        }
        // didWake is a full wake (someone at the Mac), not the brief dark wakes for maintenance.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.resumeAfterWake() }
        }
        restoreSession(checkpoint: contents?.checkpoint)
        attempt(normalizeSessionEntries)
        syncLocalWork()
        tick()
        if let channel { remoteControl = RemoteControl(store: self, channel: channel) }
        guard runTimer else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    /// Reads work-graph.json, or builds it from the journal's tasks when there isn't one yet.
    private func loadWorkGraph() {
        do {
            if let graph = try Storage.loadWorkGraph(from: directory) { workGraph = graph; return }
            let current = journal.openSession?.todos ?? []
            let review = journal.sessions.first { $0.id == journal.pendingReviewID }?.todos ?? []
            workGraph = WorkGraph.migrating(journal.draft + current + review)
            if !workGraph.nodes.isEmpty { try Storage.saveWorkGraph(workGraph, in: directory) }
        } catch {
            workGraphWritable = false
            workImportMessage = "\(error.localizedDescription) Work can't be changed until this is fixed, so the file is left as it is."
        }
    }
    var profile: Profile { state.profiles.first { $0.id == state.selectedProfileID } ?? state.profiles[0] }
    var active: Bool { state.session != nil }
    /// Hardcore Mode holds until the work target is reached; overtime can be ended, quit or updated freely.
    var locked: Bool { WorkLog.hardcoreHolds(locked: state.session?.locked == true, session: workLog, at: now) }
    /// Whether the open session has reached its target, so it can be finished (and is counting overtime).
    var targetReached: Bool { workLog?.targetReached(at: now) == true }
    var canEdit: Bool { !locked && (profile.passwordHash == nil || unlockedProfiles.contains(profile.id)) && !active }
    var timerText: String {
        guard let log = workLog else { return WorkStats.clock(journal.hours * 3600) }
        if log.phase == .break { return WorkStats.clock(log.breakBalance(at: now)) }
        // Past the target, the timer counts overtime up instead of work down.
        if log.targetReached(at: now) { return "+" + WorkStats.clock(log.seconds(.overtime, at: now)) }
        return WorkStats.clock(log.remaining(at: now))
    }
    /// Starts a session from the plan, and a week if none is under way. `hours`, if given, becomes the plan's work
    /// target as the session starts.
    func start(hours: Double? = nil) throws {
        if active { throw NotApplicable("A session is already running.") }
        // The read problem's message is already on screen.
        guard writable else { throw NotApplicable(Self.unwritableMessage) }
        now = clock()
        if journal.pendingReviewID != nil {
            presentReview()
            throw NotApplicable("Review your last session in Lock In before starting a new one.")
        }
        let hours = hours ?? journal.hours
        guard JournalState.isValidTarget(hours: hours) else { throw LockInError("Use a work target between 0 and 24 hours.") }
        let todos = journal.plannedTasks
        guard todos.allSatisfy(\.validLink) else { throw LockInError("Use full web links (https://…) for tasks.") }
        var log = WorkLog(todos: todos, targetSeconds: hours * 3600, now: clock())
        log.breakMinutesPerHour = profile.breakMinutesPerHour
        try commitJournal { journal in
            journal.hours = hours
            if journal.openWeekIndex == nil { journal.weeks.append(WorkWeek(targetSeconds: journal.weekTargetHours * 3600, now: log.startedAt)) }
            journal.sessions.append(log)
        }
        state.session = FocusSession(profile: profile, locked: lockSession)
        runHook(.start); persist(); tick()
    }
    /// The Focus menu command and the global shortcut: start a session, or ask why you're pausing the running one.
    func toggleFocus() { if active { requestPause() } else { attempt { try start() } } }
    /// Asks for a pause reason: every interruption leaves an explanation. Hardcore Mode allows pauses, since they
    /// are recorded; it only holds the session open until its target.
    func requestPause() {
        guard workLog != nil else { return }
        showPause = true; NSApp?.showMainWindow()
    }
    /// Brings up the pending review in the main window.
    func presentReview() {
        guard journal.pendingReviewID != nil else { return }
        page = .focus; showReview = true; NSApp?.showMainWindow()
    }
    /// Whether Lock In can quit now. Hardcore Mode refuses until the target is reached; a running work or break
    /// phase asks for a pause reason first, so the time away is recorded.
    func shouldQuit() -> Bool {
        if locked { message = Self.hardcoreQuitMessage; return false }
        if let log = workLog, log.phase != .pause { requestPause(); return false }
        persist(); return true
    }
    func pause(reason: String) throws {
        try changePhase(hook: .pause) { log, now in
            if log.phase == .pause { throw NotApplicable("Already paused.") }
            guard log.pause(reason: reason, at: now) else { throw LockInError("Pausing needs a reason.") }
        }
        showPause = false
    }
    /// Sleep pauses work or a break; time asleep is recorded as a pause either way.
    func pauseForSleep() {
        guard let phase = workLog?.phase, phase != .pause else { return }
        attempt { try pause(reason: "Mac went to sleep") }
        if let interval = workLog?.intervals.last, interval.kind == .pause { sleepPause = (interval.id, phase) }
    }
    /// Waking picks up where sleep left off, but only if sleep's pause is still the current interval:
    /// a pause you started, or anything you resumed or ended while the Mac slept, is left alone.
    /// A break goes back to being a break if there's break time left; otherwise work resumes.
    func resumeAfterWake() {
        guard let sleep = sleepPause else { return }
        sleepPause = nil
        guard let log = workLog, log.intervals.last?.id == sleep.id else { return }
        if sleep.phase == .break, log.breakBalance(at: clock()) >= 1 {
            attempt { try changePhase(hook: .break) { log, now in log.transition(to: .break, at: now) } }
        } else {
            attempt { try resume() }
        }
    }
    func takeBreak() throws {
        try changePhase(hook: .break) { log, now in
            if log.phase == .break { throw NotApplicable("Already on a break.") }
            if log.phase == .pause { throw LockInError("Resume before taking a break.") }
            guard log.takeBreak(at: now) else {
                if log.breakMinutesPerHour == 0 { throw LockInError("This session doesn't earn breaks.") }
                throw LockInError("Work earns \(log.breakRateText). No break time is available yet.")
            }
        }
    }
    func resume() throws {
        try changePhase(hook: .resume) { log, now in
            if log.phase?.isFocused == true { throw NotApplicable("Already working.") }
            log.transition(to: log.focusPhase(at: now), at: now)
        }
    }
    /// Checks and applies a phase change to the open session as it stands now. It must be saved before hooks or
    /// blocking reflect it.
    private func changePhase(hook: HookEvent, _ change: (inout WorkLog, Date) throws -> Void) throws {
        guard let index = journal.openSessionIndex else { throw NotApplicable("No session is running.") }
        let now = clock()
        var log = journal.sessions[index]
        log.advance(at: now)
        try change(&log, now)
        try commitJournal { $0.sessions[index] = log }
        if log.phase?.isFocused != true { blocker.deactivate() }
        runHook(hook)
    }
    /// `lockin://update`, sent by Scripts/install.sh (and so by `lockin upgrade`): pauses a working or break phase,
    /// remembers to resume after relaunch, then quits.
    /// A pause you started yourself is left alone. Hardcore Mode refuses, as it does for any quit.
    func quitForUpdate() {
        guard !locked else { message = Self.hardcoreQuitMessage; return }
        if let log = workLog, log.phase != .pause {
            guard attempt({ try pause(reason: "Updating Lock In") }), let log = workLog else { return }
            guard attempt({ try commitJournal { $0.resumeAfterUpdateID = log.intervals.last?.id } }) else { return }
        }
        terminate()
    }
    /// Ends a session that has reached its target, overtime included, and opens the review.
    func finishSession() throws {
        guard let index = journal.openSessionIndex else { throw NotApplicable("No session is running.") }
        now = clock()
        journal.sessions[index].advance(at: now)
        guard journal.sessions[index].complete(at: now) else {
            let left = WorkStats.clock(journal.sessions[index].remaining(at: now))
            throw NotApplicable("\(left) of work left. To stop early: lockin end <reason>")
        }
        conclude(journal.sessions[index])
    }
    /// Closes the open session before its target so a fresh one can be planned (e.g. the next morning).
    func endSession(reason: String) throws {
        guard let index = journal.openSessionIndex else { throw NotApplicable("No session is running.") }
        if locked { throw LockInError("Hardcore Mode is active. The session can end once its target is reached.") }
        now = clock()
        journal.sessions[index].advance(at: now)
        guard journal.sessions[index].endEarly(reason: reason, at: now) else { throw LockInError("Ending a session early needs a reason.") }
        // The review is presented once the end-session sheet has dismissed (see MainView); swapping sheets in one update is unreliable.
        conclude(journal.sessions[index], presentReview: !showEndSession)
    }
    private func conclude(_ log: WorkLog, presentReview present: Bool = true) {
        runHook(.stop); state.session = nil; blocker.deactivate()
        journal.pendingReviewID = log.id; showPause = false; showEndSession = false
        persist()
        if present { presentReview() } else { page = .focus; NSApp?.showMainWindow() }
    }
    func tick() {
        now = clock()
        if let index = journal.openSessionIndex {
            let previous = journal.sessions[index].phase
            journal.sessions[index].advance(at: now)
            let phase = journal.sessions[index].phase
            if phase != previous {
                // advance() only ends a spent break or moves work into overtime.
                if phase == .overtime && previous == .work {
                    runHook(.overtime); NSApp?.showMainWindow()
                } else {
                    runHook(.resume)
                }
                persist()
            } else if now.timeIntervalSince(lastCheckpoint) >= 10 {
                persist()
            }
        }
        if let session = state.session, workLog?.phase?.isFocused == true, enforceBlocking { blocker.enforce(profile: session.profile) }
        else { blocker.deactivate() }
    }
    /// Picks up the open session, or the review, where the last run left off.
    private func restoreSession(checkpoint: Date?) {
        if let index = journal.openSessionIndex {
            if state.session == nil { state.session = FocusSession(profile: profile, locked: false) }
            // Time while the app was not running earns no credit. Preserve it as an interruption.
            if let checkpoint, clock().timeIntervalSince(checkpoint) > 15 {
                journal.sessions[index].advance(at: checkpoint)
                _ = journal.sessions[index].pause(reason: "App was not running; resumed from saved checkpoint", at: checkpoint)
            }
        } else if state.session != nil {
            // Enforcement without an open session, e.g. its file couldn't be read: nothing to enforce.
            state.session = nil
        }
        if let last = journal.sessions.last, last.endedAt != nil, !last.reviewed {
            journal.pendingReviewID = last.id
            state.session = nil
        }
        showReview = journal.pendingReviewID != nil
        if let pauseID = journal.resumeAfterUpdateID {
            journal.resumeAfterUpdateID = nil
            if workLog?.intervals.last?.id == pauseID { attempt { try resume() } } else { persist() }
        }
    }
    /// Saves ~/.lockin: settings, and each session file that changed. The open session's file is always written,
    /// since it carries the checkpoint.
    func save() throws {
        guard writable else { throw LockInError(Self.unwritableMessage) }
        do { try writer.write(preferences: state, journal: journal, checkpoint: clock()) }
        catch { throw LockInError("Could not save to ~/.lockin: \(error.localizedDescription)") }
        lastCheckpoint = clock()
    }
    /// `save` where the failure can only be shown in the window. While saved data is unreadable, that problem's
    /// message stays on screen instead.
    @discardableResult func persist() -> Bool { writable && attempt(save) }
    static let unwritableMessage = "Lock In isn't saving anything until the problem reading ~/.lockin is fixed."
    /// Runs `body`, showing its error in the window if it throws. `NotApplicable` isn't shown.
    @discardableResult func attempt(_ body: () throws -> Void) -> Bool {
        do { try body(); return true }
        catch is NotApplicable { return false }
        catch { message = error.localizedDescription; return false }
    }
    /// Restores the in-memory journal on failure. StorageWriter tracks each successful file write
    /// so a later save can reconcile a partially written journal.
    func commitJournal(_ change: (inout JournalState) throws -> Void) throws {
        let previous = journal
        do {
            try change(&journal)
            journal.normalizeWorkEntries(using: workGraph)
            try save()
        } catch { journal = previous; throw error }
        syncLocalWork()
    }
    func runHook(_ event: HookEvent) {
        guard let session = state.session, let script = session.profile.hooks[event.rawValue], !script.isBlank else { return }
        let process = Process(); process.executableURL = URL(fileURLWithPath: "/bin/zsh"); process.arguments = ["-c", script]
        process.environment = ProcessInfo.processInfo.environment.merging([
            // LOCKIN_MODE is kept for existing hook scripts; every session is now a timed work target.
            "LOCKIN_EVENT": event.rawValue, "LOCKIN_PROFILE": session.profile.name, "LOCKIN_MODE": "Timer"
        ]) { _, new in new }
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { message = "Workflow failed to start: \(error.localizedDescription)" }
    }
    func handleURL(_ url: URL) {
        guard url.scheme == "lockin" else { return }
        switch url.host {
        case "start": attempt { try start() }
        case "stop", "pause": requestPause()
        case "finish": attempt { try finishSession() }
        case "break": attempt { try takeBreak() }
        case "resume": attempt { try resume() }
        case "update": quitForUpdate()
        default: break
        }
    }
}

/// A request that doesn't apply to the current state, such as resuming while already working. The app's controls
/// only offer what applies, so the app ignores these; the CLI reports them.
struct NotApplicable: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
