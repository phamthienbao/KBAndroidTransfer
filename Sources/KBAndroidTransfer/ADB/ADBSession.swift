import Foundation

/// What an install is waiting on, so the sheet can tell the user what to do.
enum InstallPhase: Sendable, Equatable {
    case connecting
    /// The phone is showing "Allow USB debugging?" for this Mac.
    case waitingForApproval
    case sending
    /// All bytes are on the phone; Android is installing, and may ask the user to confirm.
    case installing
}

/// Installs APKs over ADB, opened per batch and closed after it, so the app never
/// keeps the phone's ADB interface away from other tools for longer than an install.
///
/// libusb calls block, so like `MTPSession` everything runs on a dedicated serial queue.
actor ADBSession {
    private let queue = DispatchSerialQueue(label: "app.kbandroidtransfer.adb")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var transport: ADBTransport?
    private var maxPayload = ADBSession.legacyPayload
    private var features: Set<String> = []
    private var nextLocalID: UInt32 = 1

    // EXTERNAL: values from adb's protocol.txt and adb.h.
    private static let version: UInt32 = 0x0100_0001
    private static let legacyPayload = 4096
    // MAGIC: adb's own MAX_PAYLOAD; the phone answers with its limit and the smaller one wins.
    private static let hostPayload: UInt32 = 1024 * 1024
    private static let headerSize = 24
    // MAGIC: adb's original payload size; a phone announcing less is not trusted to mean it.
    private static let minimumPayload: UInt32 = 4096
    // MAGIC: only "Success" or "Failure [CODE: …]" matter; this bounds what a phone can make us hold.
    private static let maxOutput = 64 * 1024
    // MAGIC: messages for other streams or stray AUTH tokens; a real phone sends a handful.
    private static let maxSkippedMessages = 500

    private static let replyTimeout: TimeInterval = 10
    // MAGIC: long enough for someone to find the phone and tap Allow.
    private static let approvalTimeout: TimeInterval = 120
    // MAGIC: a large game plus a confirmation on the phone (HyperOS asks for USB installs).
    private static let installTimeout: TimeInterval = 600

    // MARK: - Connection

    func open(at location: USBLocation, key: ADBKey, cancel: ProgressSink,
              phase: @escaping @Sendable (InstallPhase) -> Void) throws {
        close()
        phase(.connecting)
        transport = try ADBTransport.open(at: location)
        do {
            try handshake(key: key, cancel: cancel, phase: phase)
        } catch {
            Log.debug("ADBSession.open: handshake failed: \(error)")
            close()
            throw error
        }
    }

    func close() {
        transport = nil
        features = []
        maxPayload = Self.legacyPayload
    }

    private func handshake(key: ADBKey, cancel: ProgressSink,
                           phase: @escaping @Sendable (InstallPhase) -> Void) throws {
        try send(.connect, Self.version, Self.hostPayload, Data("host::\0".utf8), cancel: cancel)

        var signed = false
        var sentPublicKey = false
        var deadline = Date().addingTimeInterval(Self.replyTimeout)
        for _ in 0..<Self.maxSkippedMessages {
            guard let message = try receive(until: deadline, cancel: cancel, resync: true) else {
                throw signed ? ADBError.notAllowed : ADBError.disconnected
            }
            switch message.command {
            case .connect:
                maxPayload = Int(max(Self.minimumPayload, min(message.arg1, Self.hostPayload)))
                features = Self.features(fromBanner: message.payload)
                return
            case .auth where message.arg0 == AuthType.token.rawValue:
                if !signed {
                    signed = true
                    try send(.auth, AuthType.signature.rawValue, 0, try key.sign(token: message.payload), cancel: cancel)
                } else if !sentPublicKey {
                    // The phone does not know this key yet: hand it over and wait for the tap.
                    sentPublicKey = true
                    try send(.auth, AuthType.publicKey.rawValue, 0, key.publicKeyPayload, cancel: cancel)
                    phase(.waitingForApproval)
                    deadline = Date().addingTimeInterval(Self.approvalTimeout)
                }
            default:
                continue
            }
        }
        throw ADBError.disconnected
    }

    /// The banner looks like "device::ro.product.name=x;ro.product.model=y;features=cmd,shell_v2,…".
    private static func features(fromBanner payload: Data) -> Set<String> {
        let banner = String(decoding: payload, as: UTF8.self).trimmingCharacters(in: .controlCharacters)
        guard let range = banner.range(of: "features=") else { return [] }
        let list = banner[range.upperBound...].prefix { $0 != ";" }
        return Set(list.split(separator: ",").map(String.init))
    }

    // MARK: - Install

    /// Streams the APK straight into Android's package installer: nothing is left in the
    /// phone's storage afterwards, and the file on the Mac is only read.
    func install(apkAt url: URL, cancel: ProgressSink,
                 phase: @escaping @Sendable (InstallPhase) -> Void) throws {
        guard transport != nil else { throw ADBError.disconnected }
        // EXTERNAL: adbd lists "cmd" when `cmd package install -S` exists (Android 7+).
        guard features.contains("cmd") else { throw ADBError.unsupported }

        let name = url.lastPathComponent
        let fd = Foundation.open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw ADBError.localFile(name: name) }
        defer { Foundation.close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else {
            throw ADBError.localFile(name: name)
        }
        let size = UInt64(info.st_size)

        let localID = nextLocalID
        nextLocalID &+= 1
        let service = "exec:cmd package 'install' -r -S \(size)\0"
        try send(.open, localID, 0, Data(service.utf8), cancel: cancel)

        var stream = Stream(localID: localID, name: name)
        do {
            try waitForOkay(&stream, cancel: cancel)
            phase(.sending)
            var buffer = [UInt8](repeating: 0, count: maxPayload)
            var sent: UInt64 = 0
            cancel.report(sent: 0, total: size)
            while sent < size {
                let count = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, min($0.count, Int(size - sent))) }
                guard count > 0 else { throw ADBError.localFile(name: name) }
                try send(.write, localID, stream.remoteID, Data(buffer[0..<count]), cancel: cancel)
                try waitForOkay(&stream, cancel: cancel)
                sent += UInt64(count)
                cancel.report(sent: sent, total: size)
            }
        } catch {
            // Closing the stream makes Android drop the half-written install session. Only a
            // cancel leaves the link on a message boundary; after any other error it is broken.
            if error as? ADBError == .cancelled, !stream.closedByPhone, stream.remoteID != 0 {
                do {
                    try send(.close, localID, stream.remoteID, Data(), cancel: nil)
                } catch {
                    Log.debug("ADBSession.install: close after cancel failed: \(error)")
                }
            }
            throw error
        }

        // Every byte is on the phone now: a cancel can no longer stop the install, so the
        // wait ignores it rather than pretend.
        phase(.installing)
        try waitForClose(&stream, cancel: nil)

        let lines = String(decoding: stream.output, as: UTF8.self)
            .split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        // EXTERNAL: adb itself treats a "Success" line as the only sign of success.
        if !lines.contains(where: { $0.hasPrefix("Failure") }), lines.contains("Success") { return }
        Log.debug("ADBSession.install \(name): \(Self.loggable(stream.output))")
        throw ADBError.installFailed(name: name, code: Self.failureCode(in: lines.joined(separator: "\n")))
    }

    private static func loggable(_ output: Data) -> String {
        String(decoding: output.prefix(2048), as: UTF8.self)
            .unicodeScalars.filter { $0 == "\n" || !CharacterSet.controlCharacters.contains($0) }
            .map(String.init).joined()
    }

    /// "Failure [INSTALL_FAILED_VERSION_DOWNGRADE: Downgrade detected …]" → the code.
    static func failureCode(in output: String) -> String {
        guard let open = output.range(of: "Failure [") else { return "" }
        let rest = output[open.upperBound...]
        return String(rest.prefix { $0 != ":" && $0 != "]" && !$0.isWhitespace })
    }

    // MARK: - Streams

    private struct Stream {
        let localID: UInt32
        let name: String
        var remoteID: UInt32 = 0
        var output = Data()
        var closedByPhone = false

        mutating func append(_ payload: Data) {
            output.append(payload.prefix(max(0, ADBSession.maxOutput - output.count)))
        }
    }

    /// Waits for the phone to accept what was sent. Output the phone writes meanwhile
    /// (an early failure message) is collected and acknowledged, or the phone stalls.
    private func waitForOkay(_ stream: inout Stream, cancel: ProgressSink?) throws {
        let deadline = Date().addingTimeInterval(Self.installTimeout)
        for _ in 0..<Self.maxSkippedMessages {
            guard let message = try receive(until: deadline, cancel: cancel) else { throw ADBError.disconnected }
            guard message.arg1 == stream.localID else { continue }
            switch message.command {
            case .okay:
                stream.remoteID = message.arg0
                return
            case .write:
                stream.remoteID = message.arg0
                stream.append(message.payload)
                try send(.okay, stream.localID, stream.remoteID, Data(), cancel: nil)
            case .close:
                stream.closedByPhone = true
                // A stream closed before it opened means the phone has no such service.
                guard stream.remoteID != 0 else { throw ADBError.unsupported }
                throw ADBError.installFailed(name: stream.name, code: Self.failureCode(
                    in: String(decoding: stream.output, as: UTF8.self)))
            default:
                continue
            }
        }
        throw ADBError.disconnected
    }

    private func waitForClose(_ stream: inout Stream, cancel: ProgressSink?) throws {
        let deadline = Date().addingTimeInterval(Self.installTimeout)
        while true {
            guard let message = try receive(until: deadline, cancel: cancel) else { throw ADBError.disconnected }
            guard message.arg1 == stream.localID else { continue }
            switch message.command {
            case .write:
                stream.append(message.payload)
                try send(.okay, stream.localID, stream.remoteID, Data(), cancel: nil)
            case .close:
                stream.closedByPhone = true
                do {
                    try send(.close, stream.localID, stream.remoteID, Data(), cancel: nil)
                } catch {
                    // The phone already closed its side; the result below is what matters.
                    Log.debug("ADBSession.waitForClose: closing reply failed: \(error)")
                }
                return
            default:
                continue
            }
        }
    }

    // MARK: - Messages

    private enum Command: UInt32 {
        case connect = 0x4E58_4E43  // CNXN
        case auth = 0x4854_5541     // AUTH
        case open = 0x4E45_504F     // OPEN
        case okay = 0x5941_4B4F     // OKAY
        case close = 0x4553_4C43    // CLSE
        case write = 0x4554_5257    // WRTE
    }

    private enum AuthType: UInt32 {
        case token = 1
        case signature = 2
        case publicKey = 3
    }

    private struct Message {
        let command: Command
        let arg0: UInt32
        let arg1: UInt32
        let payload: Data
    }

    /// `cancel` is checked once, before the first byte; a started message is always finished.
    private func send(_ command: Command, _ arg0: UInt32, _ arg1: UInt32, _ payload: Data,
                      cancel: ProgressSink?) throws {
        guard let transport else { throw ADBError.disconnected }
        if cancel?.isCancelled == true { throw ADBError.cancelled }
        var header = Data(capacity: Self.headerSize)
        let checksum = payload.reduce(UInt32(0)) { $0 &+ UInt32($1) }
        for word in [command.rawValue, arg0, arg1, UInt32(payload.count), checksum, command.rawValue ^ 0xFFFF_FFFF] {
            withUnsafeBytes(of: word.littleEndian) { header.append(contentsOf: $0) }
        }
        // ORDER: adbd reads the header and the payload as two separate USB transfers.
        let deadline = Date().addingTimeInterval(Self.replyTimeout)
        try transport.write(header, until: deadline)
        if !payload.isEmpty { try transport.write(payload, until: deadline) }
    }

    /// Nil when nothing arrives before the deadline. Unknown commands are skipped. With
    /// `resync`, a damaged header (left over from a cancelled earlier batch) is skipped too.
    private func receive(until deadline: Date, cancel: ProgressSink?, resync: Bool = false) throws -> Message? {
        guard let transport else { throw ADBError.disconnected }
        for _ in 0..<Self.maxSkippedMessages {
            if Date() >= deadline { return nil }
            guard let header = try transport.read(count: Self.headerSize, until: deadline,
                                                   isCancelled: { cancel?.isCancelled == true }) else { return nil }
            let words = (0..<6).map { i in
                header[(i * 4)..<(i * 4 + 4)].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * $1.offset) }
            }
            guard words[5] == words[0] ^ 0xFFFF_FFFF, Int(words[3]) <= max(maxPayload, Int(Self.hostPayload)) else {
                if resync { continue }
                Log.debug("ADBSession.receive: malformed header")
                throw ADBError.disconnected
            }
            var payload = Data()
            if words[3] > 0 {
                guard let body = try transport.read(count: Int(words[3]), until: Date().addingTimeInterval(Self.replyTimeout),
                                                    isCancelled: { false }) else { throw ADBError.disconnected }
                payload = body
            }
            if let command = Command(rawValue: words[0]) {
                return Message(command: command, arg0: words[1], arg1: words[2], payload: payload)
            }
        }
        throw ADBError.disconnected
    }
}
