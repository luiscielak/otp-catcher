import Foundation
import OTPCatcherCore
import OTPExtractor

struct IncomingCode: Sendable {
    var value: String
    var sender: String
    var source: CodeSource
    var date: Date
    var live: Bool
}

actor GmailPoller {
    private let client: GmailClient
    private var seen: SeenIdentifierStore
    private var seeded = false

    init(client: GmailClient) {
        self.client = client
        self.seen = SeenIdentifierStore(defaultsKey: "seen.gmail.ids")
    }

    func poll() async throws -> [IncomingCode] {
        let ids = try await client.listRecentMessageIDs()
        var incoming: [IncomingCode] = []
        let liveCutoff = Date().addingTimeInterval(-120)
        let firstPass = !seeded
        seeded = true

        for id in ids where !seen.contains(id) {
            seen.insert(id)
            let message = try await client.fetch(id)
            let live = !firstPass || message.date >= liveCutoff
            let text = [message.subject, message.snippet, message.body]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            guard let extracted = CodeExtractor.extract(
                from: text,
                context: .init(
                    sender: message.from,
                    subject: message.subject,
                    isShortMessage: false
                )
            ) else { continue }

            let headerName = SenderParser.fromEmailHeader(message.from)
            let sender = SenderParser.inferServiceName(from: text, fallback: headerName)
            incoming.append(
                IncomingCode(
                    value: extracted.value,
                    sender: sender,
                    source: .gmail,
                    date: message.date,
                    live: live
                )
            )
        }
        return incoming
    }
}
