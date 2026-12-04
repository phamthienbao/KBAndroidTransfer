import os

enum Log {
    private static let logger = Logger(subsystem: "app.kbandroidtransfer", category: "mtp")

    /// Compiled out of release builds so device names, paths and libmtp
    /// error text never reach the user's system log.
    static func debug(_ message: @autoclosure () -> String) {
        #if DEBUG
        let text = message()
        logger.debug("\(text, privacy: .public)")
        #endif
    }
}
