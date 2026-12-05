import Foundation
import LockInCore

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
