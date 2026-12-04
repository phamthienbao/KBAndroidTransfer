import SwiftUI

/// Finder-style path at the bottom of the window. Each ancestor is a button that jumps
/// back to it; the current folder is plain text. Item count and free space sit on the right.
struct PathBar: View {
    let model: BrowserModel
    let selectionCount: Int

    var body: some View {
        HStack(spacing: Metrics.crumbSpacing) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Metrics.crumbSpacing) {
                        ForEach(Array(crumbs.enumerated()), id: \.offset) { index, name in
                            if index > 0 {
                                Image(systemName: "chevron.right")
                                    .imageScale(.small)
                                    .foregroundStyle(.tertiary)
                            }
                            crumb(name, depth: index)
                                .id(index)
                        }
                    }
                }
                // Left-aligned like Finder; a deep path scrolls so the current folder stays visible.
                .onChange(of: crumbs.count, initial: true) { _, count in
                    proxy.scrollTo(count - 1, anchor: .trailing)
                }
            }

            Spacer(minLength: Metrics.edge)

            if model.isLoading {
                ProgressView().controlSize(.small)
            }
            Text(summary)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, Metrics.edge)
        .padding(.vertical, Metrics.barVertical)
    }

    @ViewBuilder
    private func crumb(_ name: String, depth: Int) -> some View {
        if depth == crumbs.count - 1 {
            Text(name)
                .padding(.horizontal, Metrics.crumbHorizontal)
                .padding(.vertical, Metrics.crumbVertical)
        } else {
            Button(name) { model.goTo(depth: depth) }
                .buttonStyle(CrumbButtonStyle())
                .disabled(model.isBusy)
        }
    }

    private var crumbs: [String] {
        [model.selectedStorage?.name ?? ""] + model.folderStack.map(\.name)
    }

    private var summary: String {
        let count = model.entries.count
        let items = selectionCount > 0 ? L.selectedCount(selectionCount, of: count) : L.itemCount(count)
        guard let storage = model.selectedStorage, storage.capacityBytes > 0 else { return items }
        return items + " · " + L.freeSpace(Formatting.bytes(storage.freeBytes), of: Formatting.bytes(storage.capacityBytes))
    }
}

/// A path segment: neutral text on a faint capsule, darker while pressed.
private struct CrumbButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, Metrics.crumbHorizontal)
            .padding(.vertical, Metrics.crumbVertical)
            .background(configuration.isPressed ? Tint.pressed : Tint.rest, in: Capsule())
            .contentShape(Capsule())
    }
}
