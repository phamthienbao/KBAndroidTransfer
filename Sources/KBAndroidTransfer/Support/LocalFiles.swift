import Foundation

/// Mac-side file helpers for downloads. Names come from the device, so they are
/// untrusted: they are sanitised before touching the file system, and nothing
/// that already exists is ever opened for writing.
enum LocalFiles {
    // SECURITY: a device-supplied name like "../x" or "a/b" must not escape the
    // folder the user picked.
    static func safeName(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty || cleaned == "." || cleaned == ".." { return "_" }
        return cleaned
    }

    /// Creates a new empty file with `name`, or "name 2", "name 3"… if taken.
    /// O_EXCL makes the check and the create one step, so an existing file is never truncated.
    static func createUniqueFile(named name: String, in folder: URL) throws -> (fd: Int32, url: URL) {
        for candidate in candidates(for: safeName(name), in: folder) {
            let fd = open(candidate.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            if fd >= 0 { return (fd, candidate) }
            guard errno == EEXIST else {
                Log.debug("LocalFiles.createUniqueFile: open \(candidate.path) failed, errno \(errno)")
                throw MTPError.localFile(path: candidate.lastPathComponent)
            }
        }
        throw MTPError.localFile(path: name)
    }

    static func createUniqueDirectory(named name: String, in folder: URL) throws -> URL {
        for candidate in candidates(for: safeName(name), in: folder) {
            if mkdir(candidate.path, 0o755) == 0 { return candidate }
            guard errno == EEXIST else {
                Log.debug("LocalFiles.createUniqueDirectory: mkdir \(candidate.path) failed, errno \(errno)")
                throw MTPError.localFile(path: candidate.lastPathComponent)
            }
        }
        throw MTPError.localFile(path: name)
    }

    // MAGIC: a cap so a pathological folder cannot spin forever; nobody keeps 10 000 copies.
    private static let maxCopies = 10_000

    /// "photo.jpg", "photo 2.jpg", "photo 3.jpg", …
    private static func candidates(for name: String, in folder: URL) -> some Sequence<URL> {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        return (1...maxCopies).lazy.map { counter -> URL in
            guard counter > 1 else { return folder.appendingPathComponent(name) }
            let next = ext.isEmpty || base.isEmpty ? "\(name) \(counter)" : "\(base) \(counter).\(ext)"
            return folder.appendingPathComponent(next)
        }
    }
}
