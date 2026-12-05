import Foundation

/// A refusal or failure whose message is shown to the user as it is, in the app or by the CLI.
public struct LockInError: LocalizedError {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// A service refusing requests for now. Further requests to it would fail the same way, so work in progress stops.
public struct RateLimitedError: LocalizedError {
    public var service: String
    public init(service: String) { self.service = service }
    public var errorDescription: String? { "\(service) is rate limiting requests. Wait before refreshing." }
}
