import Foundation
import CSQLite

package struct SelaError: LocalizedError {
    package let errorDescription: String?
    package init(_ message: String) { errorDescription = message }
}

package final class Archive {
    private var db: OpaquePointer?

    package init(path: String) throws {
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw failure }
        sqlite3_busy_timeout(db, 1500)
        try run("CREATE TABLE IF NOT EXISTS meetings(id TEXT PRIMARY KEY, payload BLOB NOT NULL)")
        try run("PRAGMA secure_delete = ON")
    }

    deinit { sqlite3_close(db) }

    private var failure: SelaError {
        SelaError("SQLite: " + String(cString: sqlite3_errmsg(db)))
    }

    private func run(_ sql: String, id: UUID? = nil, data: Data? = nil,
                     row: ((Data) throws -> Void)? = nil) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw failure }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if let id, sqlite3_bind_text(statement, 1, id.uuidString, -1, transient) != SQLITE_OK { throw failure }
        if let data {
            let status = data.withUnsafeBytes {
                sqlite3_bind_blob(statement, 2, $0.baseAddress, Int32($0.count), transient)
            }
            guard status == SQLITE_OK else { throw failure }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                if let row, let ptr = sqlite3_column_blob(statement, 0) {
                    try row(Data(bytes: ptr, count: Int(sqlite3_column_bytes(statement, 0))))
                }
            case SQLITE_DONE: return
            default: throw failure
            }
        }
    }

    package func save(_ meeting: Meeting) throws {
        try run("INSERT OR REPLACE INTO meetings VALUES (?,?)", id: meeting.id, data: JSONEncoder().encode(meeting))
    }

    package func all() throws -> [Meeting] {
        var meetings: [Meeting] = []
        try run("SELECT payload FROM meetings") {
            meetings.append(try JSONDecoder().decode(Meeting.self, from: $0))
        }
        return meetings.sorted { $0.date > $1.date }
    }

    package func delete(_ id: UUID) throws {
        try run("DELETE FROM meetings WHERE id=?", id: id)
    }
}
