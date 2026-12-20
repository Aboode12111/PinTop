import Foundation

/// Diagnostics, written only when the PINTOP_DEBUG environment variable is set
/// (the automated tests set it). PinTop is silent otherwise.
/// PINTOP_DEBUG=1 prints to the terminal; PINTOP_DEBUG=/path/to/file appends there.
enum Log {
    private static let setting = ProcessInfo.processInfo.environment["PINTOP_DEBUG"]
    static var enabled: Bool { setting != nil }

    /// The file diagnostics go to, when PINTOP_DEBUG names one.
    static var file: String? {
        guard let setting, setting.hasPrefix("/") else { return nil }
        return setting
    }

    static func debug(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        let line = Data(("[PinTop] " + message() + "\n").utf8)
        guard let file else {
            FileHandle.standardError.write(line)
            return
        }
        if !FileManager.default.fileExists(atPath: file) {
            FileManager.default.createFile(atPath: file, contents: nil)
        }
        guard let handle = FileHandle(forWritingAtPath: file) else { return }
        handle.seekToEndOfFile()
        handle.write(line)
        handle.closeFile()
    }
}
