import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The APK install tab: a drop zone that installs, never copies. Dropping on a storage
/// tab copies the same file instead, so each place does exactly one thing.
struct InstallerView: View {
    let model: BrowserModel

    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: Metrics.cardSpacing) {
            Image(systemName: "arrow.down.app")
                .font(.system(size: Metrics.installSymbol))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(L.installDropTitle)
                .font(.title3.weight(.semibold))

            Text(L.installDropMessage)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Metrics.cardTextWidth)
                .fixedSize(horizontal: false, vertical: true)

            Button(L.installPick, action: pickAPKs)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!model.canModify)
        }
        .padding(Metrics.cardPadding)
        .glassCard(cornerRadius: Metrics.cardCorner)
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard model.canModify else { return false }
            model.installAPKs(urls)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted, model.canModify {
                Label(L.installDropHere, systemImage: "arrow.down.app")
                    .font(.title3.weight(.semibold))
                    .padding(Metrics.cardPadding)
                    .glassCard(cornerRadius: Metrics.cardCorner)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
    }

    private func pickAPKs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if let apk = UTType(filenameExtension: "apk") { panel.allowedContentTypes = [apk] }
        panel.prompt = L.installPickPrompt
        guard panel.runModal() == .OK else { return }
        model.installAPKs(panel.urls)
    }
}
