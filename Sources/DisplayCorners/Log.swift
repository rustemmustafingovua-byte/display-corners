import Foundation

enum Log {
    private static var enabled = false
    private static let path = NSHomeDirectory() + "/.local/state/display-corners/debug.log"
    private static let lock = NSLock()

    static func setup(debug: Bool) {
        enabled = debug
        guard debug else { return }
        try? FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        line("--- launch pid=\(ProcessInfo.processInfo.processIdentifier) ---")
    }

    static func line(_ message: String) {
        guard enabled else { return }
        lock.lock()
        defer { lock.unlock() }
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "\(stamp) \(message)\n"
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: path, contents: Data(text.utf8))
        }
    }
}
