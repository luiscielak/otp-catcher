import Foundation
import OTPCatcherCore

struct GmailMessageSummary: Sendable {
    var id: String
    var from: String
    var subject: String
    var snippet: String
    var body: String
    var date: Date
    var labelIds: [String]
    var listUnsubscribe: String?

    var isSocialOrForums: Bool {
        labelIds.contains("CATEGORY_SOCIAL") || labelIds.contains("CATEGORY_FORUMS")
    }

    var isPromotions: Bool {
        labelIds.contains("CATEGORY_PROMOTIONS")
    }

    var isBulk: Bool {
        isPromotions || !(listUnsubscribe ?? "").isEmpty
    }
}

actor GmailClient {
    enum ClientError: LocalizedError {
        case http(Int, String)
        var errorDescription: String? {
            switch self {
            case .http(let code, let body):
                return "Gmail API error (\(code)): \(body)"
            }
        }
    }

    private struct ListResponse: Decodable {
        var messages: [Ref]?
        struct Ref: Decodable { var id: String }
    }

    private struct Message: Decodable {
        var id: String
        var snippet: String?
        var internalDate: String?
        var labelIds: [String]?
        var payload: Payload?
    }

    private struct Payload: Decodable {
        var mimeType: String?
        var headers: [Header]?
        var body: Body?
        var parts: [Payload]?
    }

    private struct Header: Decodable {
        var name: String
        var value: String
    }

    private struct Body: Decodable {
        var data: String?
    }

    private let auth: GmailAuth

    init(auth: GmailAuth) {
        self.auth = auth
    }

    func listRecentMessageIDs() async throws -> [String] {
        let query = GmailQuery.recentCodes()
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "maxResults", value: "20"),
        ]
        guard let listURL = components.url else {
            throw ClientError.http(400, "Could not build Gmail list URL.")
        }
        let data = try await get(listURL)
        let decoded = try JSONDecoder().decode(ListResponse.self, from: data)
        return decoded.messages?.map(\.id) ?? []
    }

    func fetch(_ id: String) async throws -> GmailMessageSummary {
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/\(encodedID)")!
        components.queryItems = [URLQueryItem(name: "format", value: "full")]
        guard let messageURL = components.url else {
            throw ClientError.http(400, "Could not build Gmail message URL.")
        }
        let data = try await get(messageURL)
        let message = try JSONDecoder().decode(Message.self, from: data)
        let headers = message.payload?.headers ?? []
        let from = headers.first { $0.name.caseInsensitiveCompare("From") == .orderedSame }?.value ?? ""
        let subject = headers.first { $0.name.caseInsensitiveCompare("Subject") == .orderedSame }?.value ?? ""
        let listUnsubscribe = headers.first { $0.name.caseInsensitiveCompare("List-Unsubscribe") == .orderedSame }?.value
        let plain = firstBody(in: message.payload, preferring: "text/plain")
        let html = firstBody(in: message.payload, preferring: "text/html")
        let millis = TimeInterval(message.internalDate ?? "") ?? 0
        let date = millis > 0 ? Date(timeIntervalSince1970: millis / 1000) : Date()
        return GmailMessageSummary(
            id: message.id,
            from: from,
            subject: subject,
            snippet: message.snippet ?? "",
            body: plain.isEmpty ? html : plain,
            date: date,
            labelIds: message.labelIds ?? [],
            listUnsubscribe: listUnsubscribe
        )
    }

    private func firstBody(in payload: Payload?, preferring mime: String) -> String {
        guard let payload else { return "" }
        if payload.mimeType?.lowercased().contains(mime) == true,
           let data = payload.body?.data,
           let decoded = decodeBase64URL(data)
        {
            return decoded
        }
        if let parts = payload.parts {
            for part in parts {
                let found = firstBody(in: part, preferring: mime)
                if !found.isEmpty { return found }
            }
        }
        if mime == "text/plain", let data = payload.body?.data, let decoded = decodeBase64URL(data) {
            return decoded
        }
        return ""
    }

    private func decodeBase64URL(_ value: String) -> String? {
        var s = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s.append("=") }
        guard let data = Data(base64Encoded: s) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        let token = try await auth.validAccessToken()
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ClientError.http(http.statusCode, body)
        }
        return data
    }
}
