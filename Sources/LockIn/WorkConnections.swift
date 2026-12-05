import Foundation
import Security
import LockInCore

enum LinearCredential {
    private static let service = "app.lockin.mac.linear"
    private static let account = "personal-api-key"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read() throws -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw LockInError("Couldn't read the Linear key from Keychain (\(status)).")
        }
        return key
    }
    static func save(_ key: String) throws {
        let data = Data(key.trimmed.utf8)
        guard !data.isEmpty else { throw LockInError("Enter a Linear personal API key.") }
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw LockInError("Couldn't save the Linear key in Keychain.") }
        } else if status != errSecSuccess { throw LockInError("Couldn't update the Linear key in Keychain.") }
    }
    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw LockInError("Couldn't remove the Linear key from Keychain.") }
    }
}

enum WorkConnections {
    static var importer: WorkImporter {
        WorkImporter(fetchLinear: { input in
            guard let key = try LinearCredential.read() else {
                throw LockInError("Add your Linear personal API key in Connections first.")
            }
            return try await linear(key: key).fetch(input)
        }, enrichGitHub: { try await github(token: GitHubToken.shared ?? GitHubToken()).enrich($0) })
    }

    static func linear(key: String) -> LinearGraphClient {
        LinearGraphClient { query, variables in
            try Task.checkCancellation()
            var request = URLRequest(url: URL(string: "https://api.linear.app/graphql")!)
            request.httpMethod = "POST"; request.timeoutInterval = 30
            request.setValue(key, forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if code == 429 { throw RateLimitedError(service: "Linear") }
                throw LockInError("Linear request failed (HTTP \(code)). Check the key and connection.")
            }
            return data
        }
    }

    static func github(token: GitHubToken) -> GitHubGraphClient {
        GitHubGraphClient(request: { route in
            try await gitHub(URLRequest(url: URL(string: "https://api.github.com/" + route)!), token: token)
        }, readinessRequest: { reference in
            let parts = reference.repository.split(separator: "/").map(String.init)
            var pages: [Data] = [], cursor: String?
            repeat {
                var variables: [String: Any] = ["owner": parts[0], "name": parts[1], "number": reference.number]
                if let cursor { variables["endCursor"] = cursor }
                var request = URLRequest(url: URL(string: "https://api.github.com/graphql")!)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: ["query": GitHubReadinessResponse.query, "variables": variables])
                let page = try await gitHub(request, token: token)
                pages.append(page)
                cursor = GitHubReadinessResponse.nextCursor(after: page)
            } while cursor != nil && pages.count < 20
            // An array of pages, as the decoder expects; one left unread fails it as incomplete.
            return Data("[".utf8) + pages.joined(separator: Data(",".utf8)) + Data("]".utf8)
        })
    }

    /// Ephemeral, so responses read with the user's token are never cached on disk.
    private static let session = URLSession(configuration: .ephemeral)

    /// Sends a read request to GitHub's API with the token gh signed in with.
    private static func gitHub(_ request: URLRequest, token: GitHubToken) async throws -> Data {
        var request = request
        request.timeoutInterval = 30
        request.setValue("Bearer " + (try await token.value()), forHTTPHeaderField: "Authorization")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch let error as URLError where error.code == .cancelled { throw CancellationError() }
        catch let error as URLError where error.code == .timedOut { throw LockInError("GitHub request timed out. Check your connection.") }
        let http = response as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        if (200..<300).contains(code) { return data }
        if code == 401 { throw LockInError("GitHub rejected the GitHub CLI sign-in. Run gh auth login.") }
        // GitHub signals both its primary and secondary limits with 403 or 429 and these headers.
        if code == 429 || (code == 403 && (http?.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0"
                                          || http?.value(forHTTPHeaderField: "retry-after") != nil)) {
            throw RateLimitedError(service: "GitHub")
        }
        throw LockInError("GitHub couldn't read this repository. Run gh auth login and check repository access.")
    }
}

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
