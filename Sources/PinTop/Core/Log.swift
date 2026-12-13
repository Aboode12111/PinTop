import Foundation

/// Diagnostics, printed only when the PINTOP_DEBUG environment variable is set
/// (the automated tests set it). PinTop is silent otherwise.
enum Log {
    static let enabled = ProcessInfo.processInfo.environment["PINTOP_DEBUG"] != nil

    static func debug(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        FileHandle.standardError.write(Data(("[PinTop] " + message() + "\n").utf8))
    }
}
