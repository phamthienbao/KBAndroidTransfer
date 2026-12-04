import Foundation

enum ADBError: Error, Equatable {
    /// No ADB interface on the bus: USB debugging is off, or no phone is plugged in.
    case notFound
    /// Another program (adb, Android Studio, scrcpy) holds the phone's ADB interface.
    case inUse
    /// The phone never accepted this Mac's key.
    case notAllowed
    /// The phone is too old for streamed installs (Android 7 and later have them).
    case unsupported
    case keyUnavailable
    case disconnected
    case cancelled
    case installFailed(name: String, code: String)
    case localFile(name: String)

    var userMessage: String {
        switch self {
        case .notFound: L.adbNotFound
        case .inUse: L.adbInUse
        case .notAllowed: L.adbNotAllowed
        case .unsupported: L.adbUnsupported
        case .keyUnavailable: L.adbKeyUnavailable
        case .disconnected: L.adbDisconnected
        case .cancelled: L.installCancelled
        case .installFailed(let name, let code): Self.installMessage(name: name, code: code)
        case .localFile(let name): L.errorLocalFile(name)
        }
    }

    // EXTERNAL: codes are Android PackageManager's INSTALL_FAILED_* / INSTALL_PARSE_FAILED_*
    // names, read from the "Failure [CODE: detail]" line that `cmd package install` prints.
    private static func installMessage(name: String, code: String) -> String {
        switch code {
        case "INSTALL_FAILED_USER_RESTRICTED", "INSTALL_FAILED_ABORTED":
            L.installRestricted(name)
        case "INSTALL_FAILED_VERSION_DOWNGRADE":
            L.installDowngrade(name)
        case "INSTALL_FAILED_UPDATE_INCOMPATIBLE", "INSTALL_FAILED_SHARED_USER_INCOMPATIBLE":
            L.installSignature(name)
        case "INSTALL_FAILED_INSUFFICIENT_STORAGE":
            L.installNoSpace(name)
        case "INSTALL_FAILED_OLDER_SDK":
            L.installOlderAndroid(name)
        case "INSTALL_FAILED_NO_MATCHING_ABIS":
            L.installWrongCPU(name)
        case _ where code.hasPrefix("INSTALL_PARSE_FAILED"):
            L.installBadFile(name)
        default:
            L.installGeneric(name)
        }
    }
}
