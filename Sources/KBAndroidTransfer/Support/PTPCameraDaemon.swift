import Foundation

enum PTPCameraDaemon {
    // WORKAROUND: macOS's ptpcamerad (used by Photos and Image Capture) claims every
    // MTP/PTP device on plug-in, so libusb cannot open it. launchd restarts the
    // daemon on demand, so stopping it right before opening the device is enough.
    static func stop() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["ptpcamerad"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            Log.debug("PTPCameraDaemon.stop: killall failed: \(error)")
        }
    }
}
