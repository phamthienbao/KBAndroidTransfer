import CLibMTP
import Foundation

/// The single owner of the libmtp device handle.
///
/// libmtp is not thread-safe and its calls block for as long as a transfer
/// takes (minutes for a large game file), so every call runs on one dedicated
/// serial queue instead of the shared Swift concurrency pool.
actor MTPSession {
    private let queue = DispatchSerialQueue(label: "app.kbandroidtransfer.usb")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>?
    // ASSUMPTION: libmtp keeps pointers into the raw device list while the device is open,
    // so the list is freed only after the device is released.
    private var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_t>?

    private static let openAttempts = 2

    // EXTERNAL: the MTP spec's handle for "root of the storage". libmtp only turns
    // parent 0 into this on its SendObjectPropList path; devices it treats as Android
    // (the Switch with DBI included) take the SendObjectInfo path, where 0 is passed
    // through and DBI rejects it with 0x2009 Invalid Object Handle.
    private static let rootHandle: UInt32 = 0xFFFF_FFFF

    init() {
        LIBMTP_Init()
    }

    var isConnected: Bool { device != nil }

    func isAnyDeviceAttached() -> Bool {
        var raw: UnsafeMutablePointer<LIBMTP_raw_device_t>?
        var count: Int32 = 0
        let result = LIBMTP_Detect_Raw_Devices(&raw, &count)
        free(raw)
        return result == LIBMTP_ERROR_NONE && count > 0
    }

    func connect() throws -> DeviceInfo {
        disconnect()

        var raw: UnsafeMutablePointer<LIBMTP_raw_device_t>?
        var count: Int32 = 0
        let result = LIBMTP_Detect_Raw_Devices(&raw, &count)
        guard result == LIBMTP_ERROR_NONE, let found = raw, count > 0 else {
            free(raw)
            throw MTPError.noDevice
        }

        var opened: UnsafeMutablePointer<LIBMTP_mtpdevice_t>?
        for attempt in 1...Self.openAttempts where opened == nil {
            PTPCameraDaemon.stop()
            opened = LIBMTP_Open_Raw_Device_Uncached(found)
            if opened == nil {
                Log.debug("MTPSession.connect: open attempt \(attempt) failed")
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        guard let opened else {
            free(found)
            throw MTPError.cannotOpen
        }

        device = opened
        rawDevices = found
        do {
            let info = try readDeviceInfo(rawEntry: found.pointee.device_entry)
            guard !info.storages.isEmpty else { throw MTPError.deviceLocked }
            return info
        } catch {
            // A half-opened session is useless; release it so Reconnect starts clean.
            disconnect()
            if case MTPError.operationFailed(.readStorages) = error { throw MTPError.deviceLocked }
            throw error
        }
    }

    /// Where the open device sits on USB, so the APK install reaches this same device.
    func usbLocation() -> USBLocation? {
        guard device != nil, let rawDevices else { return nil }
        return USBLocation(bus: rawDevices.pointee.bus_location, address: rawDevices.pointee.devnum)
    }

    func disconnect() {
        if let device {
            LIBMTP_Release_Device(device)
        }
        device = nil
        free(rawDevices)
        rawDevices = nil
    }

    func refreshStorages() throws -> [MTPStorage] {
        try readStorages(try requireDevice())
    }

    func list(_ location: MTPLocation) throws -> [MTPEntry] {
        let device = try requireDevice()
        LIBMTP_Clear_Errorstack(device)

        let parent = location.folderID ?? Self.rootHandle
        var node = LIBMTP_Get_Files_And_Folders(device, location.storageID, parent)
        if node == nil, LIBMTP_Get_Errorstack(device) != nil {
            throw failure(on: device, action: .readFolder)
        }

        var entries: [MTPEntry] = []
        while let file = node {
            entries.append(Self.entry(from: file.pointee))
            node = file.pointee.next
            LIBMTP_destroy_file_t(file)
        }
        return entries
    }

    func createFolder(named name: String, in location: MTPLocation) throws -> UInt32 {
        let device = try requireDevice()
        LIBMTP_Clear_Errorstack(device)
        let newID = name.withCString { cName in
            // libmtp takes a mutable char*; hand it a private copy.
            let copy = strdup(cName)
            defer { free(copy) }
            return LIBMTP_Create_Folder(device, copy, location.folderID ?? Self.rootHandle, location.storageID)
        }
        guard newID != 0 else { throw failure(on: device, action: .createFolder(name: name)) }
        return newID
    }

    func delete(objectID: UInt32) throws {
        let device = try requireDevice()
        LIBMTP_Clear_Errorstack(device)
        guard LIBMTP_Delete_Object(device, objectID) == 0 else {
            throw failure(on: device, action: .delete)
        }
    }

    /// Streams a local file to the device and returns the new object's ID. Memory
    /// stays flat whatever the file size, because libmtp reads the descriptor in chunks.
    func upload(fileAt url: URL, to location: MTPLocation, progress: ProgressSink) throws -> UInt32 {
        let device = try requireDevice()
        LIBMTP_Clear_Errorstack(device)

        // O_NONBLOCK: a FIFO dropped by mistake must not hang the USB queue on open.
        let fd = open(url.path, O_RDONLY | O_NONBLOCK)
        guard fd >= 0 else { throw MTPError.localFile(path: url.lastPathComponent) }
        defer { close(fd) }

        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw MTPError.localFile(path: url.lastPathComponent)
        }
        _ = fcntl(fd, F_SETFL, 0)

        guard let file = LIBMTP_new_file_t() else { throw MTPError.operationFailed(.upload(name: url.lastPathComponent)) }
        defer { LIBMTP_destroy_file_t(file) }  // also frees the strdup'd filename
        file.pointee.filename = strdup(url.lastPathComponent)
        file.pointee.filesize = UInt64(info.st_size)
        // A non-zero parent also stops libmtp from moving typed files (photos, songs)
        // into a default folder; UNKNOWN makes sure of it for the PropList path too.
        file.pointee.parent_id = location.folderID ?? Self.rootHandle
        file.pointee.storage_id = location.storageID
        file.pointee.filetype = LIBMTP_FILETYPE_UNKNOWN

        let context = Unmanaged.passRetained(progress)
        defer { context.release() }
        let result = LIBMTP_Send_File_From_File_Descriptor(
            device, fd, file, mtpProgressTrampoline, UnsafeRawPointer(context.toOpaque()))
        guard result == 0 else {
            // libmtp creates the object before sending data and leaves it behind on
            // failure; a truncated game file next to the real ones is worse than nothing.
            let partialID = file.pointee.item_id
            let error = progress.isCancelled ? MTPError.cancelled : failure(on: device, action: .upload(name: url.lastPathComponent))
            if partialID != 0, self.device != nil, LIBMTP_Delete_Object(device, partialID) != 0 {
                Log.debug("MTPSession.upload: could not remove partial object \(partialID)")
            }
            if let device = self.device { LIBMTP_Clear_Errorstack(device) }
            throw error
        }
        return file.pointee.item_id
    }

    /// Saves an object into `folder` under a new name that does not exist yet,
    /// and returns where it went.
    @discardableResult
    func download(objectID: UInt32, name: String, into folder: URL, progress: ProgressSink) throws -> URL {
        let device = try requireDevice()
        LIBMTP_Clear_Errorstack(device)

        let (fd, url) = try LocalFiles.createUniqueFile(named: name, in: folder)

        let context = Unmanaged.passRetained(progress)
        let result = LIBMTP_Get_File_To_File_Descriptor(
            device, objectID, fd, mtpProgressTrampoline, UnsafeRawPointer(context.toOpaque()))
        context.release()
        close(fd)

        guard result == 0 else {
            // The file was created by us a moment ago (O_EXCL), so removing it cannot
            // touch anything of the user's. A half-written copy looks real in Finder.
            if unlink(url.path) != 0 {
                Log.debug("MTPSession.download: could not remove partial \(url.path), errno \(errno)")
            }
            if progress.isCancelled {
                LIBMTP_Clear_Errorstack(device)
                throw MTPError.cancelled
            }
            throw failure(on: device, action: .download(name: name))
        }
        return url
    }

    // MARK: - Private

    private func requireDevice() throws -> UnsafeMutablePointer<LIBMTP_mtpdevice_t> {
        guard let device else { throw MTPError.notConnected }
        return device
    }

    /// Turns a libmtp failure into a user-facing error. When the device has gone
    /// from the bus the handle is dead, so it is released here and the caller sees
    /// `.disconnected` instead of a generic failure.
    private func failure(on device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>, action: MTPAction) -> MTPError {
        var codes: [LIBMTP_error_number_t] = []
        var node = LIBMTP_Get_Errorstack(device)
        while let error = node {
            let text = error.pointee.error_text.map { String(cString: $0) } ?? "?"
            Log.debug("MTPSession: \(action) failed: \(error.pointee.errornumber.rawValue) \(text)")
            codes.append(error.pointee.errornumber)
            node = error.pointee.next
        }
        LIBMTP_Clear_Errorstack(device)

        // A USB-layer error means the handle is dead even if the device is back on the
        // bus (quick replug, responder restarted); only a fresh open can recover.
        let linkLost = codes.contains(LIBMTP_ERROR_USB_LAYER) || codes.contains(LIBMTP_ERROR_CONNECTING)
        if linkLost || !isAnyDeviceAttached() {
            disconnect()
            return .disconnected
        }
        if codes.contains(LIBMTP_ERROR_STORAGE_FULL) {
            return .storageFull
        }
        return .operationFailed(action)
    }

    private func readDeviceInfo(rawEntry: LIBMTP_device_entry_t) throws -> DeviceInfo {
        let device = try requireDevice()
        let name = Self.takeString(LIBMTP_Get_Friendlyname(device))
            ?? Self.takeString(LIBMTP_Get_Modelname(device))
            ?? rawEntry.product.map { String(cString: $0) }
            ?? L.genericDevice
        return DeviceInfo(name: name, storages: try readStorages(device), isAndroid: Self.isAndroid(device))
    }

    // EXTERNAL: Android's MTP responder lists the "android.com" vendor extension; libmtp
    // keys its own Android handling on the same name (libmtp.c).
    private static func isAndroid(_ device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>) -> Bool {
        var current = device.pointee.extensions
        while let ext = current {
            if let name = ext.pointee.name, String(cString: name) == "android.com" { return true }
            current = ext.pointee.next
        }
        return false
    }

    private func readStorages(_ device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>) throws -> [MTPStorage] {
        LIBMTP_Clear_Errorstack(device)
        // Returns 1, not 0, on success for devices without GetStorageInfo (libmtp.c).
        guard LIBMTP_Get_Storage(device, Int32(LIBMTP_STORAGE_SORTBY_NOTSORTED)) >= 0 else {
            throw failure(on: device, action: .readStorages)
        }
        var storages: [MTPStorage] = []
        var node = device.pointee.storage
        while let storage = node {
            let s = storage.pointee
            let description = s.StorageDescription.map { String(cString: $0) }
            storages.append(MTPStorage(
                id: s.id,
                name: description.flatMap { $0.isEmpty ? nil : $0 } ?? L.storageFallback(storages.count + 1),
                // libmtp fills in all-ones when the device cannot report sizes.
                freeBytes: s.FreeSpaceInBytes == UInt64.max ? 0 : s.FreeSpaceInBytes,
                capacityBytes: s.MaxCapacity == UInt64.max ? 0 : s.MaxCapacity))
            node = s.next
        }
        return storages
    }

    /// For libmtp getters that return a malloc'd string the caller must free.
    private static func takeString(_ pointer: UnsafeMutablePointer<CChar>?) -> String? {
        guard let pointer else { return nil }
        defer { free(pointer) }
        let value = String(cString: pointer)
        return value.isEmpty ? nil : value
    }

    private static func entry(from file: LIBMTP_file_t) -> MTPEntry {
        MTPEntry(
            id: file.item_id,
            storageID: file.storage_id,
            name: file.filename.map { String(cString: $0) } ?? L.unnamed,
            size: file.filesize,
            modified: file.modificationdate > 0 ? Date(timeIntervalSince1970: TimeInterval(file.modificationdate)) : nil,
            isFolder: file.filetype == LIBMTP_FILETYPE_FOLDER)
    }
}
