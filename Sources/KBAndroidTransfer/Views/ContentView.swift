import AppKit
import SwiftUI

struct ContentView: View {
    @State private var model = BrowserModel()
    @State private var selection = Set<UInt32>()
    @State private var isDropTargeted = false
    @State private var isNamingFolder = false
    @State private var newFolderName = ""
    @State private var pendingDelete: Set<UInt32>?

    var body: some View {
        Group {
            if model.isConnected {
                browser
            } else {
                WaitingView(connection: model.connection, onReconnect: model.reconnect)
            }
        }
        .frame(minWidth: 560, minHeight: 360)
        .navigationTitle(model.isConnected ? (model.isShowingInstaller ? L.installTab : currentFolderName) : "KBAndroidTransfer")
        .navigationSubtitle(model.isConnected ? model.deviceName : "")
        .toolbar { toolbar }
        .onAppear {
            model.startWatching()
            (NSApp.delegate as? AppDelegate)?.isBusy = { [model] in model.isBusy }
        }
        .onChange(of: model.entries) { selection.removeAll() }
        .sheet(isPresented: isTransferring) {
            TransferSheet(model: model)
                .interactiveDismissDisabled()
        }
        .confirmationDialog(
            conflictTitle,
            isPresented: Binding(get: { model.pendingConflict != nil }, set: { if !$0 { model.dismissConflict() } }),
            presenting: model.pendingConflict
        ) { conflict in
            Button(L.replace) { model.resolveConflict(conflict, with: .replace) }
            Button(L.skipDuplicates) { model.resolveConflict(conflict, with: .skip) }
            Button(L.cancel, role: .cancel) { model.resolveConflict(conflict, with: nil) }
        } message: { conflict in
            Text(Self.listNames(conflict.conflictingNames))
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { ids in
            Button(L.delete, role: .destructive) { model.delete(ids) }
            Button(L.cancel, role: .cancel) {}
        } message: { _ in
            Text(L.deleteMessage)
        }
        .alert(L.newFolder, isPresented: $isNamingFolder) {
            TextField(L.folderNamePlaceholder, text: $newFolderName)
            Button(L.create) { model.createFolder(named: newFolderName) }
            Button(L.cancel, role: .cancel) {}
        }
        .alert(
            L.errorTitle,
            isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })
        ) {
            Button(L.ok) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .alert(
            L.installDoneTitle,
            isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
        ) {
            Button(L.ok) {}
        } message: {
            Text(model.notice ?? "")
        }
    }

    // MARK: - Browser

    private var browser: some View {
        VStack(spacing: 0) {
            if model.storages.count > 1 || model.isAndroid {
                StorageTabs(model: model)
                Divider()
            }
            if model.isShowingInstaller {
                InstallerView(model: model)
            } else {
                files
            }
        }
    }

    private var files: some View {
        VStack(spacing: 0) {
            Table(model.entries, selection: $selection) {
                TableColumn(L.columnName) { entry in
                    Label {
                        Text(entry.name)
                    } icon: {
                        Image(nsImage: FileIcons.icon(for: entry))
                            .resizable()
                            .frame(width: Metrics.fileIcon, height: Metrics.fileIcon)
                    }
                }
                TableColumn(L.columnModified) { entry in
                    Text(Formatting.date(entry.modified))
                        .foregroundStyle(.secondary)
                }
                .width(min: 120, ideal: 160)
                TableColumn(L.columnSize) { entry in
                    Text(entry.isFolder ? "—" : Formatting.bytes(entry.size))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .width(min: 70, ideal: 90)
            }
            .contextMenu(forSelectionType: UInt32.self) { ids in
                contextMenu(for: ids)
            } primaryAction: { ids in
                openOrDownload(ids)
            }
            .onDeleteCommand {
                if model.canModify, !selection.isEmpty { pendingDelete = selection }
            }
            .overlay {
                if model.entries.isEmpty, !model.isLoading {
                    ContentUnavailableView(
                        L.emptyFolderTitle,
                        systemImage: "tray",
                        description: Text(L.emptyFolderMessage))
                }
            }

            Divider()
            PathBar(model: model, selectionCount: selection.count)
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard model.canModify else { return false }
            model.upload(urls)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted, model.canModify {
                Label(L.dropHere(currentFolderName), systemImage: "arrow.down.doc")
                    .font(.title3.weight(.semibold))
                    .padding(Metrics.cardPadding)
                    .glassCard(cornerRadius: Metrics.cardCorner)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
    }

    @ViewBuilder
    private func contextMenu(for ids: Set<UInt32>) -> some View {
        if ids.isEmpty {
            Button(L.newFolderMenu, action: promptNewFolder)
            Button(L.uploadMenu, action: pickFilesToUpload)
        } else {
            if ids.count == 1, let entry = entry(ids.first), entry.isFolder {
                Button(L.open) { model.open(entry) }
            }
            Button(L.downloadMenu) { model.download(ids) }
            Divider()
            Button(L.deleteMenu, role: .destructive) { pendingDelete = ids }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.isConnected {
            ToolbarItem(placement: .navigation) {
                Button(action: model.goUp) {
                    Label(L.goUp, systemImage: "chevron.left")
                }
                .disabled(model.folderStack.isEmpty || model.isBusy || model.isShowingInstaller)
                .keyboardShortcut(.upArrow, modifiers: .command)
                .help(L.goUpHelp)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: promptNewFolder) {
                    Label(L.newFolder, systemImage: "folder.badge.plus")
                }
                .disabled(!canEditFolder)
                .help(L.newFolderHelp)
                Button(action: pickFilesToUpload) {
                    Label(L.upload, systemImage: "arrow.up.doc")
                }
                .disabled(!canEditFolder)
                .help(L.uploadHelp)
                Button { model.download(selection) } label: {
                    Label(L.download, systemImage: "square.and.arrow.down")
                }
                .disabled(selection.isEmpty || !canEditFolder)
                .help(L.downloadHelp)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await model.reload() }
                } label: {
                    Label(L.reload, systemImage: "arrow.clockwise")
                }
                .disabled(!canEditFolder)
                .keyboardShortcut("r", modifiers: .command)
                .help(L.reloadHelp)
                Button(action: model.reconnect) {
                    Label(L.reconnect, systemImage: "cable.connector")
                }
                .disabled(model.isBusy)
                .help(L.reconnectHelp)
            }
        }
    }

    // MARK: - Actions

    private func openOrDownload(_ ids: Set<UInt32>) {
        guard ids.count == 1, let entry = entry(ids.first) else { return }
        if entry.isFolder {
            model.open(entry)
        } else {
            model.download(ids)
        }
    }

    private func promptNewFolder() {
        newFolderName = ""
        isNamingFolder = true
    }

    private func pickFilesToUpload() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = L.uploadPanelPrompt
        guard panel.runModal() == .OK else { return }
        model.upload(panel.urls)
    }

    // MARK: - Helpers

    /// Folder actions make no sense while the APK install tab is open.
    private var canEditFolder: Bool { model.canModify && !model.isShowingInstaller }

    private func entry(_ id: UInt32?) -> MTPEntry? {
        model.entries.first { $0.id == id }
    }

    private var isTransferring: Binding<Bool> {
        Binding(get: { model.transfer != nil }, set: { _ in })
    }

    private var currentFolderName: String {
        model.folderStack.last?.name ?? model.selectedStorage?.name ?? model.deviceName
    }

    private var conflictTitle: String {
        let count = model.pendingConflict?.conflictingNames.count ?? 0
        return count == 1 ? L.conflictOneTitle : L.conflictManyTitle(count)
    }

    private var deleteTitle: String {
        let count = pendingDelete?.count ?? 0
        if count == 1, let entry = entry(pendingDelete?.first) {
            return L.deleteOneTitle(entry.name)
        }
        return L.deleteManyTitle(count)
    }

    private static func listNames(_ names: [String]) -> String {
        let shown = names.prefix(5).joined(separator: "\n")
        let rest = names.count - 5
        let tail = rest > 0 ? "\n" + L.conflictMore(rest) : ""
        return shown + tail + "\n\n" + L.conflictExplain
    }
}
