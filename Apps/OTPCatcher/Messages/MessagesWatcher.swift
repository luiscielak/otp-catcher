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

    func poll() -> (status: MessagesStatus, batch: IncomingBatch) {
        if !MessagesDB.databaseExists() {
            return (.missingDatabase, IncomingBatch(codes: [], coupons: []))
        }
        if !MessagesDB.canRead() {
            return (.needsFullDiskAccess, IncomingBatch(codes: [], coupons: []))
        }

        let since = Date().addingTimeInterval(-TimeInterval(AppConstants.gmailLookbackHours * 3600))
        let rows: [MessagesRow]
        do {
            rows = try MessagesDB.recentInbound(since: since)
        } catch let error as MessagesDBError {
            switch error {
            case .needsFullDiskAccess:
                return (.needsFullDiskAccess, IncomingBatch(codes: [], coupons: []))
            case .missingDatabase:
                return (.missingDatabase, IncomingBatch(codes: [], coupons: []))
            case .openFailed, .queryFailed:
                return (.error(error.localizedDescription), IncomingBatch(codes: [], coupons: []))
            }
        } catch {
            return (.error(error.localizedDescription), IncomingBatch(codes: [], coupons: []))
        }

        var codes: [IncomingCode] = []
        var coupons: [IncomingCoupon] = []
        let firstPassCutoff = Date().addingTimeInterval(-AppConstants.firstPassMaxAge)
        let firstPass = !seeded
        seeded = true

        for row in rows where !seen.contains(row.id) {
            seen.insert(row.id)
            let handle = SenderParser.fromMessagesHandle(row.sender)
            let sender = SenderParser.brandPrefix(fromShortSMS: row.text) ?? handle
            let context = CodeExtractor.Context(
                sender: row.sender,
                subject: nil,
                isShortMessage: true,
                isBulkOrPromotions: false
            )
            let classified = MessageClassifier.classify(from: row.text, context: context)
            if firstPass, row.date < firstPassCutoff {
                if case .coupon(let extracted) = classified {
                    coupons.append(
                        IncomingCoupon(
                            code: extracted.code,
                            sender: sender,
                            offer: extracted.offer,
                            expiresAt: extracted.expiresAt,
                            expiryText: extracted.expiryText,
                            source: .messages,
                            date: row.date
                        )
                    )
                }
                continue
            }
            let live = row.date >= Date().addingTimeInterval(-120)

            switch classified {
            case .verification(let extracted):
                codes.append(
                    IncomingCode(
                        value: extracted.value,
                        sender: sender,
                        source: .messages,
                        date: row.date,
                        live: live
                    )
                )
            case .coupon(let extracted):
                coupons.append(
                    IncomingCoupon(
                        code: extracted.code,
                        sender: sender,
                        offer: extracted.offer,
                        expiresAt: extracted.expiresAt,
                        expiryText: extracted.expiryText,
                        source: .messages,
                        date: row.date
                    )
                )
            case nil:
                break
            }
        }
        return (.watching, IncomingBatch(codes: codes, coupons: coupons))
    }
}
