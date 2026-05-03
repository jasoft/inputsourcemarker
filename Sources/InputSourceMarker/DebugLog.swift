import Foundation
import OSLog

enum DebugLog {
    private static let logger = Logger(subsystem: "com.ursoftware.inputsourcemarker", category: "runtime")
    static let logFilePath: String = {
        let directory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/InputSourceMarker", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("debug.log").path
    }()

    static func info(_ message: String) {
        write("INFO", message)
    }

    static func debug(_ message: String) {
        write("DEBUG", message)
    }

    static func warning(_ message: String) {
        write("WARN", message)
    }

    private static func write(_ level: String, _ message: String) {
        let line = "[InputSourceMarker] [\(level)] \(message)"
        print(line)
        NSLog("%@", line)
        appendToFile(line)
        logger.info("\(line, privacy: .public)")
    }

    private static func appendToFile(_ line: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let entry = "\(timestamp) \(line)\n"
        guard let data = entry.data(using: .utf8) else { return }

        if !FileManager.default.fileExists(atPath: logFilePath) {
            FileManager.default.createFile(atPath: logFilePath, contents: nil)
        }

        guard let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: logFilePath)) else {
            return
        }

        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            return
        }
    }
}
