import Foundation
import SQLite3

struct MessagesRow: Sendable {
    var id: String
    var text: String
    var sender: String
    var date: Date
}

enum MessagesDBError: LocalizedError {
    case missingDatabase
    case openFailed(String)
    case queryFailed(String)
    case needsFullDiskAccess

    var errorDescription: String? {
        switch self {
        case .missingDatabase:
            return "Messages database not found. Open the Messages app once, then try again."
        case .openFailed(let message), .queryFailed(let message):
            return message
        case .needsFullDiskAccess:
            return "Grant Full Disk Access to OTP Catcher to read SMS/iMessage codes."
        }
    }
}

enum MessagesDB {
    static var defaultPath: String {
        NSHomeDirectory() + "/Library/Messages/chat.db"
    }

    static func databaseExists() -> Bool {
        FileManager.default.fileExists(atPath: defaultPath)
    }

    static func canRead() -> Bool {
        FileManager.default.isReadableFile(atPath: defaultPath)
    }

    static func recentInbound(since date: Date, limit: Int = 40) throws -> [MessagesRow] {
        let path = defaultPath
        guard FileManager.default.fileExists(atPath: path) else {
            throw MessagesDBError.missingDatabase
        }
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw MessagesDBError.needsFullDiskAccess
        }

        let opened = try openReadOnly(path)
        defer { sqlite3_close(opened) }

        sqlite3_busy_timeout(opened, 800)

        let sql = """
        SELECT message.ROWID, message.guid, message.text, message.attributedBody,
               message.date, handle.id
        FROM message
        LEFT JOIN handle ON handle.ROWID = message.handle_id
        WHERE message.is_from_me = 0
          AND message.date >= ?
        ORDER BY message.date DESC
        LIMIT ?
        """

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(opened, sql, -1, &statement, nil) == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(opened))
            throw MessagesDBError.queryFailed(message)
        }
        defer { sqlite3_finalize(statement) }

        let appleDate = nsSinceReferenceDate(date)
        sqlite3_bind_int64(statement, 1, appleDate)
        sqlite3_bind_int(statement, 2, Int32(limit))

        var rows: [MessagesRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let rowID = sqlite3_column_int64(statement, 0)
            let guid = stringColumn(statement, 1) ?? "\(rowID)"
            let text = stringColumn(statement, 2)
            let attributed = blobColumn(statement, 3)
            let dateValue = sqlite3_column_int64(statement, 4)
            let handle = stringColumn(statement, 5) ?? ""
            let body = usableText(plain: text, attributed: attributed)
            guard !body.isEmpty else { continue }
            rows.append(
                MessagesRow(
                    id: guid,
                    text: body,
                    sender: handle,
                    date: dateFromApple(dateValue)
                )
            )
        }
        return rows
    }

    private static func openReadOnly(_ path: String) throws -> OpaquePointer {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_URI
        let uri = "file:\(path)?mode=ro"
        var status = sqlite3_open_v2(uri, &handle, flags, nil)
        if status != SQLITE_OK {
            if let handle { sqlite3_close(handle) }
            handle = nil
            status = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        }
        guard status == SQLITE_OK, let opened = handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open chat.db"
            if let handle { sqlite3_close(handle) }
            if message.lowercased().contains("authorization") || message.lowercased().contains("permission") {
                throw MessagesDBError.needsFullDiskAccess
            }
            throw MessagesDBError.openFailed(message)
        }
        return opened
    }

    private static func usableText(plain: String?, attributed: Data?) -> String {
        if let plain, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plain
        }
        guard let attributed, !attributed.isEmpty else { return "" }
        return printableRuns(in: attributed)
    }

    /// Best-effort scrape of UTF-8 text out of NSAttributedString blobs.
    private static func printableRuns(in data: Data) -> String {
        var scalars: [UInt8] = []
        var runs: [String] = []
        func flush() {
            if scalars.count >= 4, let string = String(bytes: scalars, encoding: .utf8) {
                let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { runs.append(trimmed) }
            }
            scalars.removeAll(keepingCapacity: true)
        }
        for byte in data {
            if byte >= 32 && byte < 127 {
                scalars.append(byte)
            } else if byte == 10 || byte == 13 || byte == 9 {
                scalars.append(32)
            } else {
                flush()
            }
        }
        flush()
        return runs.joined(separator: " ")
    }

    private static func stringColumn(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(statement, index)
        else { return nil }
        return String(cString: pointer)
    }

    private static func blobColumn(_ statement: OpaquePointer?, _ index: Int32) -> Data? {
        guard sqlite3_column_type(statement, index) == SQLITE_BLOB else { return nil }
        let length = Int(sqlite3_column_bytes(statement, index))
        guard length > 0, let bytes = sqlite3_column_blob(statement, index) else { return nil }
        return Data(UnsafeRawBufferPointer(start: bytes, count: length))
    }

    /// Messages.date is nanoseconds since 2001-01-01 on modern macOS.
    private static func nsSinceReferenceDate(_ date: Date) -> Int64 {
        Int64(date.timeIntervalSinceReferenceDate * 1_000_000_000)
    }

    private static func dateFromApple(_ value: Int64) -> Date {
        if value > 1_000_000_000_000 {
            return Date(timeIntervalSinceReferenceDate: TimeInterval(value) / 1_000_000_000)
        }
        return Date(timeIntervalSinceReferenceDate: TimeInterval(value))
    }
}
