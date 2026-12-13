import Foundation
import SQLite3

/// A value read from SQLite.
enum SQLValue: Equatable {
    case int(Int64)
    case real(Double)
    case text(String)
    case null

    var int: Int? {
        switch self {
        case .int(let v): return Int(truncatingIfNeeded: v)
        case .real(let v): return v.isFinite ? Int(v) : nil
        case .text(let s): return Int(s)
        case .null: return nil
        }
    }

    var string: String? {
        switch self {
        case .text(let s): return s
        case .int(let v): return String(v)
        case .real(let v): return String(v)
        case .null: return nil
        }
    }
}

struct SQLiteError: Error, CustomStringConvertible {
    let description: String
}

private let transientDestructor = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// A small wrapper over the system SQLite. The app only ever opens private copies of the game's files, read-only;
/// the writable mode exists for the self-tests, which build fixture saves.
final class SQLiteDB {
    private var handle: OpaquePointer?

    init(readOnly path: String) throws {
        handle = try Self.open(path, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX)
    }

    init(creating path: String) throws {
        handle = try Self.open(path, flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX)
    }

    deinit {
        sqlite3_close(handle)
    }

    private static func open(_ path: String, flags: Int32) throws -> OpaquePointer {
        var h: OpaquePointer?
        let rc = sqlite3_open_v2(path, &h, flags, nil)
        guard rc == SQLITE_OK, let h else {
            let msg = h.map { String(cString: sqlite3_errmsg($0)) } ?? "code \(rc)"
            sqlite3_close(h)
            throw SQLiteError(description: "can't open \((path as NSString).lastPathComponent): \(msg)")
        }
        sqlite3_busy_timeout(h, 500)
        return h
    }

    /// Runs one or more statements that return nothing.
    func exec(_ sql: String) throws {
        var errmsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &errmsg) != SQLITE_OK {
            let msg = errmsg.map { String(cString: $0) } ?? lastError()
            sqlite3_free(errmsg)
            throw SQLiteError(description: msg)
        }
    }

    /// Runs a query and returns its rows, keyed by column name.
    func query(_ sql: String, _ args: [SQLValue] = []) throws -> [[String: SQLValue]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw SQLiteError(description: lastError())
        }
        defer { sqlite3_finalize(stmt) }
        for (i, arg) in args.enumerated() {
            let idx = Int32(i + 1)
            switch arg {
            case .int(let v): sqlite3_bind_int64(stmt, idx, v)
            case .real(let v): sqlite3_bind_double(stmt, idx, v)
            case .text(let s): sqlite3_bind_text(stmt, idx, s, -1, transientDestructor)
            case .null: sqlite3_bind_null(stmt, idx)
            }
        }
        var rows: [[String: SQLValue]] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw SQLiteError(description: lastError()) }
            var row: [String: SQLValue] = [:]
            for c in 0..<sqlite3_column_count(stmt) {
                let name = String(cString: sqlite3_column_name(stmt, c))
                switch sqlite3_column_type(stmt, c) {
                case SQLITE_INTEGER: row[name] = .int(sqlite3_column_int64(stmt, c))
                case SQLITE_FLOAT: row[name] = .real(sqlite3_column_double(stmt, c))
                case SQLITE_TEXT:
                    if let t = sqlite3_column_text(stmt, c) {
                        row[name] = .text(String(cString: t))
                    } else {
                        row[name] = .null
                    }
                default: row[name] = .null
                }
            }
            rows.append(row)
        }
        return rows
    }

    func tableExists(_ name: String) -> Bool {
        let rows = try? query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", [.text(name)])
        return !(rows ?? []).isEmpty
    }

    private func lastError() -> String {
        String(cString: sqlite3_errmsg(handle))
    }
}
