import SwiftUI

/// Reads progress from the model itself, so the ten-a-second progress updates
/// re-render only this sheet and not the file table behind it.
struct TransferSheet: View {
    let model: BrowserModel

    @State private var isStopping = false

    var body: some View {
        if let progress = model.transfer {
            content(progress)
        }
    }

    private func content(_ progress: TransferProgress) -> some View {
        VStack(alignment: .leading, spacing: Metrics.sheetSpacing) {
            Text(title(progress.direction))
                .font(.headline)

            Text(progress.currentName.isEmpty ? L.transferPreparing : progress.currentName)
                .lineLimit(1)
                .truncationMode(.middle)

            ProgressView(value: progress.fraction)

            if let waiting = waitingText(progress.phase) {
                Text(waiting)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(detail(progress))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            HStack {
                Spacer()
                Button(isStopping ? L.transferStopping : L.cancel) {
                    isStopping = true
                    model.cancelTransfer()
                }
                .keyboardShortcut(.cancelAction)
                // Once the APK is on the phone, Android finishes the install whatever we do.
                .disabled(isStopping || progress.phase == .installing)
            }
        }
        .padding(Metrics.sheetPadding)
        .frame(width: Metrics.sheetWidth)
    }

    private func title(_ direction: TransferDirection) -> String {
        switch direction {
        case .toDevice: L.transferToDevice
        case .toMac: L.transferToMac
        case .install: L.installTitle
        }
    }

    /// While an install waits on the phone, telling the user what to do beats a byte count.
    private func waitingText(_ phase: InstallPhase?) -> String? {
        switch phase {
        case .connecting: L.installConnecting
        case .waitingForApproval: L.installApprove
        case .installing: L.installInstalling
        case .sending, nil: nil
        }
    }

    private func detail(_ progress: TransferProgress) -> String {
        guard progress.totalBytes > 0 else { return L.transferScanning }
        var parts = ["\(Formatting.bytes(progress.sentBytes)) / \(Formatting.bytes(progress.totalBytes))"]
        let speed = Formatting.speed(progress.bytesPerSecond)
        if !speed.isEmpty { parts.append(speed) }
        if progress.fileCount > 1 {
            parts.append(L.fileOf(min(progress.fileIndex, progress.fileCount), progress.fileCount))
        }
        return parts.joined(separator: " · ")
    }
}
