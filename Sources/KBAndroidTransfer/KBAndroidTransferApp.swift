import AppKit
import SwiftUI

@main
struct KBAndroidTransferApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("KBAndroidTransfer", id: "main") {
            ContentView()
        }
        .defaultSize(width: 720, height: 480)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var isBusy: () -> Bool = { false }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Quitting mid-transfer leaves a half-written file on the device or the Mac.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard isBusy() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = L.quitTitle
        alert.informativeText = L.quitMessage
        alert.addButton(withTitle: L.quitStay)
        alert.addButton(withTitle: L.quitAnyway)
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
