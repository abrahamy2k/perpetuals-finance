import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends a body to the venue's info endpoint and returns the answer.
public protocol VenueHTTP: Sendable {
    func post(_ body: Data) async throws -> Data
}

/// One open WebSocket connection to the venue.
public protocol VenueSocket: Sendable {
    func send(_ text: String) async throws
    /// The next text message. Throws when the connection closes, including after `close()`.
    func receive() async throws -> String
    /// Closes the connection. Safe to call more than once and from any task.
    func close()
}

/// Opens WebSocket connections to the venue.
public protocol VenueSocketFactory: Sendable {
    func connect() async throws -> any VenueSocket
}

public enum VenueClientError: Error, Hashable, Sendable {
    case badURL
    case httpStatus(Int)
    /// Nothing arrived on the socket, pong included, for the liveness window.
    case silentSocket
}

// MARK: URLSession

// URLSession and its tasks are thread safe. On Apple platforms they are Sendable; the swift-corelibs
// Foundation on Linux does not mark them so, hence `@unchecked Sendable` on the wrappers below.

/// `POST /info` over URLSession. Cancelling the calling task cancels the request.
public final class URLSessionVenueHTTP: VenueHTTP, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func post(_ body: Data) async throws -> Data {
        guard let url = HyperliquidAPI.infoURL else { throw VenueClientError.badURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // The venue answers in well under a second: a request this old will not.
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let session = session
        let pending = PendingDataTask()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
                        continuation.resume(throwing: VenueClientError.httpStatus(status))
                    } else {
                        continuation.resume(returning: data ?? Data())
                    }
                }
                pending.start(task)
            }
        } onCancel: {
            pending.cancel()
        }
    }
}

/// Holds a data task so a cancellation that arrives before or after it starts still cancels it.
private final class PendingDataTask: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var isCancelled = false

    func start(_ task: URLSessionDataTask) {
        lock.lock()
        self.task = task
        let cancelled = isCancelled
        lock.unlock()
        task.resume()
        if cancelled { task.cancel() }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let task = task
        lock.unlock()
        task?.cancel()
    }
}

/// The venue socket over `URLSessionWebSocketTask`.
public final class URLSessionVenueSockets: VenueSocketFactory, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func connect() async throws -> any VenueSocket {
        guard let url = HyperliquidAPI.socketURL else { throw VenueClientError.badURL }
        let task = session.webSocketTask(with: url)
        task.resume()
        return URLSessionVenueSocket(task: task)
    }
}

/// Wraps the task. Cancelling the task makes a pending `receive()` fail, which ends the receive loop.
private final class URLSessionVenueSocket: VenueSocket, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func send(_ text: String) async throws {
        try await task.send(.string(text))
    }

    func receive() async throws -> String {
        let message = try await task.receive()
        if case .string(let text) = message { return text }
        if case .data(let data) = message { return String(bytes: data, encoding: .utf8) ?? "" }
        return ""
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}
