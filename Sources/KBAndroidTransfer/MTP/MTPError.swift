import Foundation

/// What the app was doing when a device call failed, so the message can be a
/// whole sentence in every language instead of a stitched-together fragment.
enum MTPAction: Equatable, Sendable {
    case readFolder
    case readStorages
    case createFolder(name: String)
    case delete
    case upload(name: String)
    case download(name: String)
    case other

    var failureSentence: String {
        switch self {
        case .readFolder: L.failReadFolder
        case .readStorages: L.failReadStorages
        case .createFolder(let name): L.failCreateFolder(name)
        case .delete: L.failDelete
        case .upload(let name): L.failUpload(name)
        case .download(let name): L.failDownload(name)
        case .other: L.failGeneric
        }
    }
}

enum MTPError: Error, Equatable {
    case noDevice
    case cannotOpen
    /// Open, but the device shows no storage: an Android phone does this while locked
    /// or before the user picks File transfer.
    case deviceLocked
    case notConnected
    case disconnected
    case cancelled
    case storageFull
    case notEnoughSpace(needed: UInt64, free: UInt64)
    case operationFailed(MTPAction)
    case localFile(path: String)

    /// Text shown to the user. Says what went wrong and what to try next.
    var userMessage: String {
        switch self {
        case .noDevice: L.errorNoDevice
        case .cannotOpen: L.errorCannotOpen
        case .deviceLocked: L.errorLocked
        case .notConnected: L.errorNotConnected
        case .disconnected: L.errorDisconnected
        case .cancelled: L.errorCancelled
        case .storageFull: L.errorStorageFull
        case .notEnoughSpace(let needed, let free):
            L.errorNotEnoughSpace(Formatting.bytes(needed), Formatting.bytes(free))
        case .operationFailed(let action): action.failureSentence + " " + L.retryHint
        case .localFile(let path): L.errorLocalFile(path)
        }
    }
}
