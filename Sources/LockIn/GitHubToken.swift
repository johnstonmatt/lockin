import Foundation
import LockInCore

/// The token gh is signed in with, read on the first GitHub request of an import, or of a Refresh All, and reused
/// for the rest of it. gh keeps storing and renewing it; Lock In holds it only in memory, for that one run.
actor GitHubToken {
    /// Bound for the length of a Refresh All, so all of its imports share one read of the token.
    @TaskLocal static var shared: GitHubToken?

    private var read: Task<String, Error>?

    func value() async throws -> String {
        if read == nil { read = Task.detached(priority: .userInitiated) { try GitHubToken.readFromGitHubCLI() } }
        return try await read!.value
    }

    private static func readFromGitHubCLI() throws -> String {
        let manager = FileManager.default
        let directories = ["/opt/homebrew/bin", "/usr/local/bin"] + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        guard let executable = directories.map({ URL(fileURLWithPath: $0).appendingPathComponent("gh") })
            .first(where: { manager.isExecutableFile(atPath: $0.path) }) else {
            throw LockInError("Install GitHub CLI and run gh auth login to load pull requests.")
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["auth", "token", "--hostname", "github.com"]
        var environment = ProcessInfo.processInfo.environment
        environment["GH_PROMPT_DISABLED"] = "1"
        process.environment = environment
        // A token is a single short line, so the pipe never fills before gh exits.
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + 35) == .timedOut {
            process.terminate()
            throw LockInError("GitHub CLI didn't respond. Check that gh auth status works in Terminal.")
        }
        let token = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmed
        guard process.terminationStatus == 0, !token.isEmpty else {
            throw LockInError("Sign in to GitHub CLI: run gh auth login in Terminal.")
        }
        return token
    }
}
