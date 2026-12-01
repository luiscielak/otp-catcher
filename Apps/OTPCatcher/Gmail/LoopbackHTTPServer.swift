import Foundation
import Network

/// Tiny HTTP server bound to 127.0.0.1 for the Google OAuth installed-app loopback flow.
final class LoopbackHTTPServer: @unchecked Sendable {
    enum ServerError: LocalizedError {
        case notStarted
        case failed(String)
        case timeout
        case denied(String)

        var errorDescription: String? {
            switch self {
            case .notStarted: return "OAuth redirect server did not start."
            case .failed(let message): return message
            case .timeout: return "Timed out waiting for Google sign-in. Try Connect Gmail again."
            case .denied(let message): return message
            }
        }
    }

    struct Callback: Sendable {
        var code: String?
        var state: String?
        var error: String?
    }

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.luiscielak.otpcatcher.oauth")
    private var continuation: CheckedContinuation<Callback, Error>?
    private var startedContinuation: CheckedContinuation<UInt16, Error>?

    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params, on: .any)
        self.listener = listener

        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }

        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            self.startedContinuation = continuation
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if let port = listener.port?.rawValue, let pending = self?.startedContinuation {
                        self?.startedContinuation = nil
                        pending.resume(returning: port)
                    }
                case .failed(let error):
                    if let pending = self?.startedContinuation {
                        self?.startedContinuation = nil
                        pending.resume(throwing: ServerError.failed(error.localizedDescription))
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
        return port
    }

    func waitForCallback(timeoutSeconds: TimeInterval = 180) async throws -> Callback {
        try await withThrowingTaskGroup(of: Callback.self) { group in
            group.addTask { try await self.awaitCallback() }
            group.addTask {
                let nanos = UInt64(timeoutSeconds * 1_000_000_000)
                try await Task.sleep(nanoseconds: nanos)
                throw ServerError.timeout
            }
            guard let first = try await group.next() else {
                throw ServerError.timeout
            }
            group.cancelAll()
            return first
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        if let continuation {
            self.continuation = nil
            continuation.resume(throwing: CancellationError())
        }
    }

    private func awaitCallback() async throws -> Callback {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.continuation = continuation
            }
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let error {
                connection.cancel()
                self.fail(ServerError.failed(error.localizedDescription))
                return
            }
            var next = buffer
            if let data { next.append(data) }
            if let request = String(data: next, encoding: .utf8),
               request.contains("\r\n\r\n") || isComplete
            {
                self.finish(request: request, connection: connection)
                return
            }
            if isComplete {
                connection.cancel()
                self.fail(ServerError.failed("Incomplete OAuth redirect."))
                return
            }
            self.receive(on: connection, buffer: next)
        }
    }

    private func finish(request: String, connection: NWConnection) {
        let html = """
        <!DOCTYPE html><html><head><meta charset="utf-8"><title>OTP Catcher</title></head>
        <body style="font-family:-apple-system,BlinkMacSystemFont,sans-serif;padding:48px;max-width:480px">
        <h1 style="font-size:22px">Gmail is connected</h1>
        <p>You can close this tab and return to OTP Catcher in the menu bar.</p>
        </body></html>
        """
        let body = Data(html.utf8)
        let header = """
        HTTP/1.1 200 OK\r
        Content-Type: text/html; charset=utf-8\r
        Content-Length: \(body.count)\r
        Connection: close\r
        \r
        """
        var response = Data(header.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })

        let firstLine = request.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
        let path = firstLine.split(separator: " ").dropFirst().first.map(String.init) ?? ""
        guard let url = URL(string: "http://127.0.0.1\(path)"),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else {
            fail(ServerError.failed("Malformed OAuth redirect."))
            return
        }
        let items = components.queryItems ?? []
        let callback = Callback(
            code: items.first(where: { $0.name == "code" })?.value,
            state: items.first(where: { $0.name == "state" })?.value,
            error: items.first(where: { $0.name == "error" })?.value
        )
        if let continuation {
            self.continuation = nil
            continuation.resume(returning: callback)
        }
    }

    private func fail(_ error: Error) {
        if let continuation {
            self.continuation = nil
            continuation.resume(throwing: error)
        }
    }
}
