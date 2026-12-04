import CLibUSB
import Foundation

/// The phone's ADB interface, claimed through libusb. Not thread-safe: only
/// `ADBSession` owns one, and only on its own serial queue.
final class ADBTransport {
    private let context: OpaquePointer
    private let handle: OpaquePointer
    private let interfaceNumber: Int32
    private let inEndpoint: UInt8
    private let outEndpoint: UInt8
    private let maxPacketSize: Int

    // EXTERNAL: Android's ADB interface descriptor (vendor class, subclass 0x42, protocol 1).
    private static let adbClass: UInt8 = 0xFF
    private static let adbSubclass: UInt8 = 0x42
    private static let adbProtocol: UInt8 = 0x01
    // MAGIC: each libusb wait is short so a cancel or unplug is noticed within a quarter second.
    private static let slice: UInt32 = 250

    private init(context: OpaquePointer, handle: OpaquePointer, interfaceNumber: Int32,
                 inEndpoint: UInt8, outEndpoint: UInt8, maxPacketSize: Int) {
        self.context = context
        self.handle = handle
        self.interfaceNumber = interfaceNumber
        self.inEndpoint = inEndpoint
        self.outEndpoint = outEndpoint
        self.maxPacketSize = maxPacketSize
    }

    deinit {
        libusb_release_interface(handle, interfaceNumber)
        libusb_close(handle)
        libusb_exit(context)
    }

    /// Opens the ADB interface of the device at `location`, the one MTP is browsing. It runs
    /// beside the MTP session: libmtp holds a different interface of the same device.
    static func open(at location: USBLocation) throws -> ADBTransport {
        var context: OpaquePointer?
        let initResult = libusb_init(&context)
        guard initResult == 0, let context else {
            Log.debug("ADBTransport.open: libusb_init failed code=\(initResult)")
            throw ADBError.notFound
        }

        var list: UnsafeMutablePointer<OpaquePointer?>?
        let count = libusb_get_device_list(context, &list)
        // ORDER: the list holds references into the context, so it is freed first.
        defer {
            if let list { libusb_free_device_list(list, 1) }
        }

        var device: OpaquePointer?
        if count > 0, let list {
            for index in 0..<count {
                guard let candidate = list[index],
                      UInt32(libusb_get_bus_number(candidate)) == location.bus,
                      libusb_get_device_address(candidate) == location.address else { continue }
                device = candidate
            }
        }
        guard let device, let found = findInterface(on: device) else {
            Log.debug("ADBTransport.open: no ADB interface on the browsed device (\(count) devices)")
            freeListThenExit(&list, context)
            throw ADBError.notFound
        }

        var handle: OpaquePointer?
        let openResult = libusb_open(device, &handle)
        guard openResult == 0, let handle else {
            Log.debug("ADBTransport.open: libusb_open failed code=\(openResult)")
            freeListThenExit(&list, context)
            throw ADBError.inUse
        }
        // WORKAROUND: libusb on macOS opens a device another process already holds; the
        // interface claim is what fails when adb or Android Studio owns ADB.
        let claimResult = libusb_claim_interface(handle, found.number)
        guard claimResult == 0 else {
            Log.debug("ADBTransport.open: claim failed code=\(claimResult)")
            libusb_close(handle)
            freeListThenExit(&list, context)
            throw ADBError.inUse
        }
        return ADBTransport(context: context, handle: handle, interfaceNumber: found.number,
                            inEndpoint: found.inEndpoint, outEndpoint: found.outEndpoint,
                            maxPacketSize: found.maxPacketSize)
    }

    private static func freeListThenExit(_ list: inout UnsafeMutablePointer<OpaquePointer?>?, _ context: OpaquePointer) {
        if let current = list { libusb_free_device_list(current, 1) }
        list = nil
        libusb_exit(context)
    }

    private struct FoundInterface {
        let number: Int32
        let inEndpoint: UInt8
        let outEndpoint: UInt8
        let maxPacketSize: Int
    }

    private static func findInterface(on device: OpaquePointer) -> FoundInterface? {
        var config: UnsafeMutablePointer<libusb_config_descriptor>?
        if libusb_get_active_config_descriptor(device, &config) != 0 {
            guard libusb_get_config_descriptor(device, 0, &config) == 0 else { return nil }
        }
        guard let config else { return nil }
        defer { libusb_free_config_descriptor(config) }

        for i in 0..<Int(config.pointee.bNumInterfaces) {
            let interface = config.pointee.interface[i]
            for a in 0..<Int(interface.num_altsetting) {
                let setting = interface.altsetting[a]
                guard setting.bInterfaceClass == adbClass, setting.bInterfaceSubClass == adbSubclass,
                      setting.bInterfaceProtocol == adbProtocol else { continue }
                var inEndpoint: UInt8?
                var outEndpoint: UInt8?
                var packet = 512
                for e in 0..<Int(setting.bNumEndpoints) {
                    let endpoint = setting.endpoint[e]
                    guard endpoint.bmAttributes & 0x03 == UInt8(LIBUSB_TRANSFER_TYPE_BULK.rawValue) else { continue }
                    if endpoint.bEndpointAddress & 0x80 != 0 {
                        inEndpoint = endpoint.bEndpointAddress
                    } else {
                        outEndpoint = endpoint.bEndpointAddress
                        packet = Int(endpoint.wMaxPacketSize)
                    }
                }
                if let inEndpoint, let outEndpoint, packet > 0 {
                    return FoundInterface(number: Int32(setting.bInterfaceNumber), inEndpoint: inEndpoint,
                                          outEndpoint: outEndpoint, maxPacketSize: packet)
                }
            }
        }
        return nil
    }

    // MARK: - I/O

    /// Sends a whole message part. There is no cancel in here on purpose: stopping halfway
    /// would leave the phone waiting for bytes that never come. Callers check before starting.
    func write(_ data: Data, until deadline: Date) throws {
        var bytes = [UInt8](data)
        var sent = 0
        while sent < bytes.count {
            var transferred: Int32 = 0
            let result = bytes.withUnsafeMutableBufferPointer { buffer in
                libusb_bulk_transfer(handle, outEndpoint, buffer.baseAddress! + sent,
                                     Int32(buffer.count - sent), &transferred, Self.slice)
            }
            sent += Int(transferred)
            if result == LIBUSB_ERROR_TIMEOUT.rawValue, Date() < deadline { continue }
            guard result == 0 else {
                Log.debug("ADBTransport.write: libusb code=\(result) after \(sent)/\(bytes.count) bytes")
                throw ADBError.disconnected
            }
        }
        // ORDER: a write that fills its last USB packet exactly needs an empty packet after
        // it, or the phone keeps waiting for more; adb's own macOS client does the same.
        if !bytes.isEmpty, bytes.count % maxPacketSize == 0 {
            var empty: UInt8 = 0
            var transferred: Int32 = 0
            let result = libusb_bulk_transfer(handle, outEndpoint, &empty, 0, &transferred, 1000)
            guard result == 0 else {
                Log.debug("ADBTransport.write: zero-length packet failed code=\(result)")
                throw ADBError.disconnected
            }
        }
    }

    /// Reads exactly `count` bytes, waiting until `deadline`. Returns nil on timeout
    /// only when nothing at all has arrived; a message cut off halfway is a broken link.
    /// Cancel is honoured only before the first byte, so the link stays on a message boundary.
    func read(count: Int, until deadline: Date, isCancelled: () -> Bool) throws -> Data? {
        var buffer = [UInt8](repeating: 0, count: count)
        var received = 0
        while received < count {
            if received == 0, isCancelled() { throw ADBError.cancelled }
            var transferred: Int32 = 0
            let result = buffer.withUnsafeMutableBufferPointer { pointer in
                libusb_bulk_transfer(handle, inEndpoint, pointer.baseAddress! + received,
                                     Int32(count - received), &transferred, Self.slice)
            }
            received += Int(transferred)
            if result == LIBUSB_ERROR_TIMEOUT.rawValue {
                if Date() < deadline { continue }
                if received == 0 { return nil }
                throw ADBError.disconnected
            }
            guard result == 0 else {
                Log.debug("ADBTransport.read: libusb code=\(result) after \(received)/\(count) bytes")
                throw ADBError.disconnected
            }
        }
        return Data(buffer)
    }
}
