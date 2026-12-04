import Foundation

enum TransferDirection: Sendable {
    case toDevice
    case toMac
    /// APKs streamed into Android's installer over ADB.
    case install
}

struct TransferProgress: Sendable {
    let direction: TransferDirection
    let totalBytes: UInt64
    let fileCount: Int
    let startedAt: Date

    var currentName = ""
    /// Only for installs: what the install is waiting on.
    var phase: InstallPhase?
    var fileIndex = 0
    /// Bytes of files already finished, plus bytes sent of the current one.
    var completedBytes: UInt64 = 0
    var currentFileBytes: UInt64 = 0

    var sentBytes: UInt64 { completedBytes + currentFileBytes }

    var fraction: Double {
        totalBytes == 0 ? 0 : min(1, Double(sentBytes) / Double(totalBytes))
    }

    var bytesPerSecond: Double {
        let elapsed = Date().timeIntervalSince(startedAt)
        return elapsed > 0.5 ? Double(sentBytes) / elapsed : 0
    }
}

/// One item the user dropped or picked, resolved into the work it means.
struct UploadItem: Sendable {
    let url: URL
    let isDirectory: Bool
    let byteCount: UInt64
    let fileCount: Int
}

enum ConflictPolicy: Sendable {
    case replace
    case skip
}

struct UploadConflict: Identifiable {
    let id = UUID()
    let items: [UploadItem]
    let destination: MTPLocation
    /// The destination's listing as read from the device when the drop happened.
    let existing: [MTPEntry]
    let conflictingNames: [String]
}
