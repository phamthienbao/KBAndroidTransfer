import AppKit
import UniformTypeIdentifiers

/// Finder's own icon for each kind of file, looked up by extension and kept, so a
/// folder of 5 000 photos asks the system once instead of 5 000 times.
@MainActor
enum FileIcons {
    private static var byExtension: [String: NSImage] = [:]
    private static let folder = NSWorkspace.shared.icon(for: .folder)

    static func icon(for entry: MTPEntry) -> NSImage {
        if entry.isFolder { return folder }
        let ext = (entry.name as NSString).pathExtension.lowercased()
        if let cached = byExtension[ext] { return cached }
        let type = UTType(filenameExtension: ext) ?? .data
        let image = NSWorkspace.shared.icon(for: type)
        byExtension[ext] = image
        return image
    }
}
