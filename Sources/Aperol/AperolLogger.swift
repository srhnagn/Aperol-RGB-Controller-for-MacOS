// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import Foundation
import OSLog

/// Thread-safe persistent file and unified-system logger for Aperol HID & flash diagnostics.
/// Writes to `~/Library/Logs/Aperol/aperol.log` with automatic 2 MB rotation.
public final class AperolLogger: @unchecked Sendable {
    public static let shared = AperolLogger()

    public let logFileURL: URL

    private let queue = DispatchQueue(label: "com.serhanagan.aperol.logger", qos: .utility)
    private let osLogger = Logger(subsystem: "com.serhanagan.aperol-rgb", category: "hid")
    private let maxLogBytes: UInt64 = 2 * 1024 * 1024
    private let dateFormatter: DateFormatter

    private init() {
        let fm = FileManager.default
        let libraryDir = fm.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library", isDirectory: true)
        let logDir = libraryDir
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("Aperol", isDirectory: true)
        try? fm.createDirectory(at: logDir, withIntermediateDirectories: true)
        self.logFileURL = logDir.appendingPathComponent("aperol.log")

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        self.dateFormatter = df

        info("=== Aperol Logger Initialized (\(self.logFileURL.path)) ===")
    }

    public func info(_ message: String) {
        log(level: "INFO", message)
    }

    public func warn(_ message: String) {
        log(level: "WARN", message)
    }

    public func error(_ message: String) {
        log(level: "ERR ", message)
    }

    public func debug(_ message: String) {
        log(level: "DBG ", message)
    }

    public static func hex(_ bytes: [UInt8], limit: Int = 24) -> String {
        let shown = bytes.prefix(limit).map { String(format: "%02X", $0) }.joined(separator: " ")
        if bytes.count > limit {
            return "\(shown) ... (\(bytes.count)B)"
        }
        return shown
    }

    public func readRecentLines(_ maxLines: Int = 200) -> String {
        queue.sync {
            guard let text = try? String(contentsOf: logFileURL, encoding: .utf8) else {
                return "(No diagnostic log entries recorded yet.)"
            }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            return lines.suffix(maxLines).joined(separator: "\n")
        }
    }

    public func clearLog() {
        queue.sync {
            try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
        }
        info("Diagnostic log cleared by user")
    }

    private func log(level: String, _ message: String) {
        switch level {
        case "ERR ":
            osLogger.error("\(message, privacy: .public)")
        case "WARN":
            osLogger.warning("\(message, privacy: .public)")
        default:
            osLogger.info("\(message, privacy: .public)")
        }

        let ts = queue.sync { () -> String in
            dateFormatter.string(from: Date())
        }
        let line = "[\(ts)] [\(level)] \(message)\n"
        queue.async { [logFileURL, maxLogBytes] in
            Self.appendLine(line, to: logFileURL, maxBytes: maxLogBytes)
        }
    }

    private static func appendLine(_ line: String, to url: URL, maxBytes: UInt64) {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? UInt64,
           size > maxBytes {
            let prevURL = url.deletingLastPathComponent().appendingPathComponent("aperol.prev.log")
            try? fm.removeItem(at: prevURL)
            try? fm.moveItem(at: url, to: prevURL)
        }

        guard let data = line.data(using: .utf8) else { return }
        if fm.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
