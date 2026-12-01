import Foundation
import OTPCatcherCore
import OTPExtractor

enum MessagesStatus: Equatable, Sendable {
    case off
    case watching
    case needsFullDiskAccess
    case missingDatabase
    case error(String)

    var menuLabel: String {
        switch self {
        case .off: return "Messages: off"
        case .watching: return "Messages: watching"
        case .needsFullDiskAccess: return "Messages: needs Full Disk Access"
        case .missingDatabase: return "Messages: database missing"
        case .error(let message): return "Messages: \(message)"
        }
    }
}

actor MessagesWatcher {
    private var seen: SeenIdentifierStore
    private var seeded = false

    init() {
        self.seen = SeenIdentifierStore(defaultsKey: "seen.messages.ids")
    }

    func poll() -> (status: MessagesStatus, codes: [IncomingCode]) {
        if !MessagesDB.databaseExists() {
            return (.missingDatabase, [])
        }
        if !MessagesDB.canRead() {
            return (.needsFullDiskAccess, [])
        }

        let since = Date().addingTimeInterval(-TimeInterval(AppConstants.gmailLookbackMinutes * 60))
        let rows: [MessagesRow]
        do {
            rows = try MessagesDB.recentInbound(since: since)
        } catch let error as MessagesDBError {
            switch error {
            case .needsFullDiskAccess:
                return (.needsFullDiskAccess, [])
            case .missingDatabase:
                return (.missingDatabase, [])
            case .openFailed, .queryFailed:
                return (.error(error.localizedDescription), [])
            }
        } catch {
            return (.error(error.localizedDescription), [])
        }

        var incoming: [IncomingCode] = []
        let liveCutoff = Date().addingTimeInterval(-120)
        let firstPass = !seeded
        seeded = true

        for row in rows where !seen.contains(row.id) {
            seen.insert(row.id)
            let live = !firstPass || row.date >= liveCutoff
            guard let extracted = CodeExtractor.extract(
                from: row.text,
                context: .init(
                    sender: row.sender,
                    subject: nil,
                    isShortMessage: true
                )
            ) else { continue }

            let fallback = SenderParser.fromMessagesHandle(row.sender)
            let sender = SenderParser.inferServiceName(from: row.text, fallback: fallback)
            incoming.append(
                IncomingCode(
                    value: extracted.value,
                    sender: sender,
                    source: .messages,
                    date: row.date,
                    live: live
                )
            )
        }
        return (.watching, incoming)
    }
}
