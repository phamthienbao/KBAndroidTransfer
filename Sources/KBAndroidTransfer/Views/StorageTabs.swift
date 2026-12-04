import SwiftUI

/// One tab per storage on the device, like Android File Transfer, plus an APK install
/// tab on Android. Hidden when there is a single storage and no install tab.
struct StorageTabs: View {
    let model: BrowserModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassGroup(spacing: Metrics.tabSpacing) {
                HStack(spacing: Metrics.tabSpacing) {
                    ForEach(model.storages) { storage in
                        tab(storage)
                    }
                    if model.isAndroid {
                        installTab
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.tabStripVertical)
            }
        }
        .disabled(model.isBusy)
    }

    private func tab(_ storage: MTPStorage) -> some View {
        let isSelected = !model.isShowingInstaller && storage.id == model.selectedStorageID
        return tabButton(isSelected: isSelected, action: { model.selectStorage(storage.id) }) {
            Text(storage.name)
        }
        .help(storage.capacityBytes > 0
              ? L.freeSpace(Formatting.bytes(storage.freeBytes), of: Formatting.bytes(storage.capacityBytes))
              : storage.name)
    }

    private var installTab: some View {
        tabButton(isSelected: model.isShowingInstaller, action: model.showInstaller) {
            Label(L.installTab, systemImage: "arrow.down.app")
        }
        .help(L.installTabHelp)
    }

    private func tabButton<Content: View>(isSelected: Bool, action: @escaping () -> Void,
                                          @ViewBuilder label: () -> Content) -> some View {
        Button(action: action) {
            // Same weight in both states, so tabs do not change width when selected.
            label()
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .padding(.horizontal, Metrics.tabHorizontal)
                .padding(.vertical, Metrics.tabVertical)
                .contentShape(Capsule())
                .tabBackground(isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
