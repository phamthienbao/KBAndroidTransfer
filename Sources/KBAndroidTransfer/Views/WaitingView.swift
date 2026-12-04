import AppKit
import SwiftUI

/// Shown until a device is open: the app icon on a glass card, what is happening,
/// and a Reconnect button once something has gone wrong.
struct WaitingView: View {
    let connection: BrowserModel.Connection
    let onReconnect: () -> Void

    var body: some View {
        VStack(spacing: Metrics.cardSpacing) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: Metrics.appIcon, height: Metrics.appIcon)
                .accessibilityHidden(true)

            Text(title)
                .font(.title3.weight(.semibold))

            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Metrics.cardTextWidth)
                .fixedSize(horizontal: false, vertical: true)

            if connection == .connecting {
                ProgressView()
                    .controlSize(.small)
            } else if case .failed = connection {
                Button(L.reconnect, action: onReconnect)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .padding(Metrics.cardPadding)
        .glassCard(cornerRadius: Metrics.cardCorner)
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var title: String {
        switch connection {
        case .waiting: L.waitingTitle
        case .connecting: L.connectingTitle
        case .connected: ""
        case .failed: L.failedTitle
        }
    }

    private var message: String {
        switch connection {
        case .waiting: L.waitingMessage
        case .connecting: L.connectingMessage
        case .connected: ""
        case .failed(let reason): reason
        }
    }
}
