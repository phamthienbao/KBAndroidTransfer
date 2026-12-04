import Foundation
import Security

/// The RSA key this Mac shows the phone when it asks "Allow USB debugging?".
/// The phone remembers the public half once the user ticks "Always allow".
struct ADBKey: @unchecked Sendable {
    let privateKey: SecKey
    /// Android's own public key format plus a label, as `adb` stores it in `adbkey.pub`.
    let publicKeyPayload: Data

    // SECURITY: this key opens a shell on every phone that trusted it. It lives in the
    // user's Application Support folder (folder 0700, file 0600, owned by the user), is
    // never logged, and only its signature and public half ever leave the Mac.
    static func loadOrCreate() throws -> ADBKey {
        let file: URL
        do {
            file = try keyFile()
        } catch {
            Log.debug("ADBKey.loadOrCreate: cannot prepare key folder: \(error)")
            throw ADBError.keyUnavailable
        }
        removeStaleTemporaryFiles(near: file)

        let key: SecKey
        switch readKey(at: file) {
        case .found(let existing):
            key = existing
        case .missing:
            key = try createAndStore(at: file)
        case .unusable:
            // Never overwrite a key that exists: phones that trusted it would all ask again.
            throw ADBError.keyUnavailable
        }
        return ADBKey(privateKey: key, publicKeyPayload: try publicPayload(for: key))
    }

    /// The phone sends a 20-byte token and checks it was signed with a key it trusts.
    func sign(token: Data) throws -> Data {
        // EXTERNAL: adbd's token is always 20 bytes (TOKEN_SIZE); anything else is not a phone.
        guard token.count == 20 else { throw ADBError.disconnected }
        var error: Unmanaged<CFError>?
        // ASSUMPTION: adbd treats the token as an already-computed SHA-1 digest
        // (RSA_sign with NID_sha1), so the digest variant is right, not the message one.
        guard let signature = SecKeyCreateSignature(
            privateKey, .rsaSignatureDigestPKCS1v15SHA1, token as CFData, &error) as Data?
        else {
            Log.debug("ADBKey.sign: \(error?.takeRetainedValue().localizedDescription ?? "unknown")")
            throw ADBError.keyUnavailable
        }
        return signature
    }

    // MARK: - Storage

    private enum ReadResult {
        case found(SecKey)
        case missing
        case unusable
    }

    private static func keyFile() throws -> URL {
        let folder = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("KBAndroidTransfer", isDirectory: true)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // createDirectory leaves an existing folder's mode alone.
        var info = stat()
        guard lstat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid(),
              chmod(folder.path, 0o700) == 0 else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return folder.appendingPathComponent("adbkey")
    }

    private static func readKey(at file: URL) -> ReadResult {
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else {
            if errno == ENOENT { return .missing }
            Log.debug("ADBKey.readKey: open failed errno=\(errno)")
            return .unusable
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size > 0, info.st_size < 16_384 else {
            Log.debug("ADBKey.readKey: key file is not a small regular file owned by this user")
            return .unusable
        }
        if info.st_mode & 0o077 != 0, fchmod(fd, 0o600) != 0 {
            Log.debug("ADBKey.readKey: cannot tighten key file mode errno=\(errno)")
            return .unusable
        }
        var bytes = [UInt8](repeating: 0, count: Int(info.st_size))
        let count = bytes.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
        guard count == bytes.count, let key = importPrivateKey(Data(bytes)) else {
            Log.debug("ADBKey.readKey: key file could not be read or parsed (read \(count) bytes)")
            return .unusable
        }
        return .found(key)
    }

    private static func importPrivateKey(_ der: Data) -> SecKey? {
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
        ]
        var error: Unmanaged<CFError>?
        let key = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, &error)
        if key == nil {
            Log.debug("ADBKey.importPrivateKey: \(error?.takeRetainedValue().localizedDescription ?? "unknown")")
        }
        return key
    }

    private static let temporaryPrefix = "adbkey.tmp-"

    /// A crash between writing and publishing leaves key material in a temporary file.
    private static func removeStaleTemporaryFiles(near file: URL) {
        let folder = file.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(temporaryPrefix) {
            unlink(folder.appendingPathComponent(name).path)
        }
    }

    private static func createAndStore(at file: URL) throws -> SecKey {
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits: Self.keyBits,
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error),
              let der = SecKeyCopyExternalRepresentation(key, &error) as Data?
        else {
            Log.debug("ADBKey.createAndStore: \(error?.takeRetainedValue().localizedDescription ?? "unknown")")
            throw ADBError.keyUnavailable
        }

        // The file is 0600 from the moment it exists, and link() publishes it only if no
        // key is there yet: a second copy of the app racing us keeps the first key.
        let temporary = file.deletingLastPathComponent()
            .appendingPathComponent(temporaryPrefix + UUID().uuidString)
        defer { unlink(temporary.path) }
        let fd = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else {
            Log.debug("ADBKey.createAndStore: open failed errno=\(errno)")
            throw ADBError.keyUnavailable
        }
        let written = der.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        let synced = fsync(fd) == 0
        close(fd)
        guard written == der.count, synced else {
            Log.debug("ADBKey.createAndStore: write failed errno=\(errno)")
            throw ADBError.keyUnavailable
        }
        if link(temporary.path, file.path) != 0 {
            guard errno == EEXIST, case .found(let winner) = readKey(at: file) else {
                Log.debug("ADBKey.createAndStore: publish failed errno=\(errno)")
                throw ADBError.keyUnavailable
            }
            return winner
        }
        return key
    }

    private static func publicPayload(for key: SecKey) throws -> Data {
        guard let publicKey = SecKeyCopyPublicKey(key),
              let der = SecKeyCopyExternalRepresentation(publicKey, nil) as Data?,
              let (modulus, exponent) = parseRSAPublicKey(der),
              let blob = androidPublicKey(modulus: modulus, exponent: exponent)
        else { throw ADBError.keyUnavailable }
        // The label after the key is what the phone shows under "Allow USB debugging?".
        let label = " KBAndroidTransfer@\(Host.current().localizedName ?? "Mac")"
        return Data((blob.base64EncodedString() + label).utf8) + [0]
    }

    // MARK: - Android key format

    // MAGIC: Android's RSAPublicKey struct only holds 2048-bit keys (64 words).
    static let keyBits = 2048
    private static let words = keyBits / 32

    /// Reads n and e from a PKCS#1 RSAPublicKey: SEQUENCE { INTEGER n, INTEGER e }.
    static func parseRSAPublicKey(_ der: Data) -> (modulus: [UInt8], exponent: UInt32)? {
        var reader = DERReader(bytes: [UInt8](der))
        guard let sequence = reader.read(tag: 0x30) else { return nil }
        var inner = DERReader(bytes: sequence)
        guard var modulus = inner.read(tag: 0x02), let exponentBytes = inner.read(tag: 0x02),
              exponentBytes.count <= 4 else { return nil }
        while modulus.first == 0 { modulus.removeFirst() }
        let exponent = exponentBytes.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return (modulus, exponent)
    }

    /// Builds Android's `RSAPublicKey` struct: word count, n0inv, n and R² mod n as
    /// little-endian 32-bit words, then the exponent. See adb's `android_pubkey_encode`.
    static func androidPublicKey(modulus: [UInt8], exponent: UInt32) -> Data? {
        guard modulus.count == keyBits / 8 else { return nil }
        // Big-endian bytes to little-endian words.
        let n: [UInt32] = (0..<words).map { i in
            let end = modulus.count - i * 4
            return modulus[(end - 4)..<end].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        }

        // n0inv = -1 / n[0] mod 2^32, by Newton's iteration on the odd modulus.
        var inverse: UInt32 = 1
        for _ in 0..<5 { inverse = inverse &* (2 &- n[0] &* inverse) }
        let n0inv = 0 &- inverse

        // R² mod n with R = 2^2048: start from 1 and double 4096 times, reducing as we go.
        var rr = [UInt32](repeating: 0, count: words)
        rr[0] = 1
        for _ in 0..<(2 * keyBits) {
            let carry = shiftLeftOne(&rr)
            if carry || !isLess(rr, n) { subtract(&rr, n) }
        }

        var out = Data(capacity: (3 + 2 * words) * 4)
        func append(_ word: UInt32) { withUnsafeBytes(of: word.littleEndian) { out.append(contentsOf: $0) } }
        append(UInt32(words))
        append(n0inv)
        n.forEach(append)
        rr.forEach(append)
        append(exponent)
        return out
    }

    private static func shiftLeftOne(_ value: inout [UInt32]) -> Bool {
        var carry: UInt32 = 0
        for i in value.indices {
            let next = value[i] >> 31
            value[i] = value[i] << 1 | carry
            carry = next
        }
        return carry != 0
    }

    private static func isLess(_ a: [UInt32], _ b: [UInt32]) -> Bool {
        for i in a.indices.reversed() where a[i] != b[i] { return a[i] < b[i] }
        return false
    }

    /// a -= b, ignoring the final borrow: callers only subtract when the true value is ≥ b.
    private static func subtract(_ a: inout [UInt32], _ b: [UInt32]) {
        var borrow: UInt64 = 0
        for i in a.indices {
            let difference = UInt64(a[i]) &- UInt64(b[i]) &- borrow
            a[i] = UInt32(truncatingIfNeeded: difference)
            borrow = (difference >> 63) & 1
        }
    }
}

/// Just enough DER to read the two integers of a PKCS#1 public key.
private struct DERReader {
    let bytes: [UInt8]
    var offset = 0

    mutating func read(tag: UInt8) -> [UInt8]? {
        guard offset + 2 <= bytes.count, bytes[offset] == tag else { return nil }
        offset += 1
        var length = Int(bytes[offset])
        offset += 1
        if length & 0x80 != 0 {
            let count = length & 0x7F
            guard count <= 4, offset + count <= bytes.count else { return nil }
            length = bytes[offset..<(offset + count)].reduce(0) { $0 << 8 | Int($1) }
            offset += count
        }
        guard length >= 0, offset + length <= bytes.count else { return nil }
        defer { offset += length }
        return Array(bytes[offset..<(offset + length)])
    }
}
