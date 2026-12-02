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

struct IncomingCoupon: Sendable {
    var code: String
    var sender: String
    var offer: String?
    var expiresAt: Date?
    var expiryText: String?
    var source: CodeSource
    var date: Date
}

struct IncomingBatch: Sendable {
    var codes: [IncomingCode]
    var coupons: [IncomingCoupon]
}

actor GmailPoller {
    private let client: GmailClient
    private var seen: SeenIdentifierStore
    private var seeded = false

    init(client: GmailClient) {
        self.client = client
        self.seen = SeenIdentifierStore(defaultsKey: "seen.gmail.ids")
    }

    func poll() async throws -> IncomingBatch {
        let ids = try await client.listRecentMessageIDs()
        var codes: [IncomingCode] = []
        var coupons: [IncomingCoupon] = []
        let firstPassCutoff = Date().addingTimeInterval(-AppConstants.firstPassMaxAge)
        let firstPass = !seeded
        seeded = true

        for id in ids where !seen.contains(id) {
            seen.insert(id)
            let message = try await client.fetch(id)
            if message.isSocialOrForums {
                continue
            }

            let text = [message.subject, message.snippet, message.body]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            let sender = SenderParser.fromEmailHeader(message.from)
            let context = CodeExtractor.Context(
                sender: message.from,
                subject: message.subject,
                isShortMessage: false,
                isBulkOrPromotions: message.isBulk
            )
            let classified = MessageClassifier.classify(from: text, context: context)

            // First connect: skip hours-old login codes so they don't fill the menu.
            // Coupons never notify, so still keep them from the 1-hour window.
            if firstPass, message.date < firstPassCutoff {
                if case .coupon(let extracted) = classified {
                    coupons.append(
                        IncomingCoupon(
                            code: extracted.code,
                            sender: sender,
                            offer: extracted.offer,
                            expiresAt: extracted.expiresAt,
                            expiryText: extracted.expiryText,
                            source: .gmail,
                            date: message.date
                        )
                    )
                }
                continue
            }

            let live = message.date >= Date().addingTimeInterval(-120)
            switch classified {
            case .verification(let extracted):
                codes.append(
                    IncomingCode(
                        value: extracted.value,
                        sender: sender,
                        source: .gmail,
                        date: message.date,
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
                        source: .gmail,
                        date: message.date
                    )
                )
            case nil:
                break
            }
        }
        return IncomingBatch(codes: codes, coupons: coupons)
    }
}
