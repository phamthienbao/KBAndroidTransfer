import Foundation
import os

/// Bridges libmtp's C progress callback (called on the USB queue) to the UI,
/// and carries the cancel request back the other way.
final class ProgressSink: Sendable {
    // MAGIC: libmtp reports every USB chunk (tens of thousands of calls for a 10 GB file);
    // ten UI updates a second is smooth and costs nothing.
    private static let minimumInterval: TimeInterval = 0.1

    private let cancelled = OSAllocatedUnfairLock(initialState: false)
    private let lastReport = OSAllocatedUnfairLock(initialState: Date.distantPast)
    private let onProgress: @Sendable (_ sent: UInt64, _ total: UInt64) -> Void

    init(onProgress: @escaping @Sendable (_ sent: UInt64, _ total: UInt64) -> Void) {
        self.onProgress = onProgress
    }

    var isCancelled: Bool { cancelled.withLock { $0 } }

    func cancel() { cancelled.withLock { $0 = true } }

    func report(sent: UInt64, total: UInt64) {
        let now = Date()
        let due = lastReport.withLock { last in
            guard sent >= total || now.timeIntervalSince(last) >= Self.minimumInterval else { return false }
            last = now
            return true
        }
        if due { onProgress(sent, total) }
    }
}

/// libmtp aborts the transfer when the callback returns non-zero.
let mtpProgressTrampoline: @convention(c) (UInt64, UInt64, UnsafeRawPointer?) -> Int32 = { sent, total, context in
    guard let context else { return 0 }
    let sink = Unmanaged<ProgressSink>.fromOpaque(context).takeUnretainedValue()
    if sink.isCancelled { return 1 }
    sink.report(sent: sent, total: total)
    return 0
}
