import Foundation

/// A device's bus number and address, as libusb reports them; both libraries agree.
struct USBLocation: Sendable, Equatable {
    let bus: UInt32
    let address: UInt8
}

struct MTPStorage: Identifiable, Hashable, Sendable {
    let id: UInt32
    let name: String
    let freeBytes: UInt64
    let capacityBytes: UInt64
}

struct MTPEntry: Identifiable, Hashable, Sendable {
    let id: UInt32
    let storageID: UInt32
    let name: String
    let size: UInt64
    let modified: Date?
    let isFolder: Bool
}

struct DeviceInfo: Sendable {
    let name: String
    let storages: [MTPStorage]
    /// The device's MTP responder is Android's, so ADB (and APK install) may be there.
    let isAndroid: Bool
}

/// A place on the device a file can be sent to or listed from.
/// `folderID == nil` means the root of the storage.
struct MTPLocation: Hashable, Sendable {
    let storageID: UInt32
    let folderID: UInt32?
}
