import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class BrowserModel {
    enum Connection: Equatable {
        case waiting
        case connecting
        case connected
        case failed(String)
    }

    private(set) var connection: Connection = .waiting
    private(set) var deviceName = ""
    private(set) var storages: [MTPStorage] = []
    private(set) var selectedStorageID: UInt32?
    private(set) var folderStack: [MTPEntry] = []
    /// Kept sorted (folders first, then by name) so views never re-sort.
    private(set) var entries: [MTPEntry] = []
    private(set) var isLoading = false
    /// Android's MTP responder, so the APK install tab makes sense.
    private(set) var isAndroid = false
    /// The APK install tab is open instead of a storage.
    private(set) var isShowingInstaller = false
    /// True from the first moment any change to the device starts until it ends.
    /// Every mutating action checks and sets it before its first `await`.
    private(set) var isBusy = false
    private(set) var transfer: TransferProgress?
    var alertMessage: String?
    /// Good news that still needs reading, such as which apps were installed.
    var notice: String?
    var pendingConflict: UploadConflict?

    private let session = MTPSession()
    private let adb = ADBSession()
    private var adbKey: ADBKey?
    private var activeSink: ProgressSink?
    private var cancelRequested = false
    private var watchTask: Task<Void, Never>?
    private var wasAttached = false
    private var lastFailure: MTPError?
    private var isConnecting = false
    private var lastAttemptEnded = Date.distantPast
    private var retryDelay = BrowserModel.firstRetryDelay
    private var retryingSince: Date?
    private var reloadGeneration = 0

    private static let pollInterval: Duration = .seconds(2)
    // MAGIC: every attempt stops the camera daemon and holds the USB queue, so a
    // locked or held device is retried 4, 8, 16, then every 30 s, and only for
    // 10 minutes; after that it waits for Reconnect or a replug.
    private static let firstRetryDelay: TimeInterval = 4
    private static let maxRetryDelay: TimeInterval = 30
    private static let retryWindow: TimeInterval = 10 * 60

    var currentLocation: MTPLocation? {
        selectedStorageID.map { MTPLocation(storageID: $0, folderID: folderStack.last?.id) }
    }

    var selectedStorage: MTPStorage? { storages.first { $0.id == selectedStorageID } }

    var isConnected: Bool { connection == .connected }

    var canModify: Bool { isConnected && !isBusy }

    // MARK: - Device

    /// Polls for plug and unplug. libmtp has no hotplug callback on macOS.
    func startWatching() {
        guard watchTask == nil else { return }
        watchTask = Task {
            while !Task.isCancelled {
                await pollDevice()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func reconnect() {
        guard !isBusy else { return }
        resetRetry()
        Task { await connect(silently: false) }
    }

    private func pollDevice() async {
        // ORDER: never touch the bus while an operation runs; the poll would queue
        // behind it on the session and report stale state afterwards.
        guard !isBusy, !isConnecting else { return }

        let attached = await session.isAnyDeviceAttached()
        defer { wasAttached = attached }
        // The state may have moved while the session answered.
        guard !isBusy else { return }

        switch connection {
        case .connected:
            if !attached { dropDevice(showing: .disconnected) }
        case .failed:
            if !attached {
                // A "locked" or "can't open" message means nothing once the cable is out.
                // The disconnect message stays, so the user sees why the browser went away.
                if lastFailure != .disconnected { connection = .waiting }
            } else if !wasAttached {
                resetRetry()
                await connect(silently: false)
            } else if autoRetryDue {
                // Silent: the failure message and Reconnect button stay put meanwhile.
                await connect(silently: true)
            }
        case .waiting:
            if attached {
                resetRetry()
                await connect(silently: false)
            }
        case .connecting:
            break
        }
    }

    private var autoRetryDue: Bool {
        guard let lastFailure, lastFailure == .deviceLocked || lastFailure == .cannotOpen,
              let retryingSince, Date().timeIntervalSince(retryingSince) < Self.retryWindow else { return false }
        return Date().timeIntervalSince(lastAttemptEnded) >= retryDelay
    }

    private func resetRetry() {
        retryDelay = Self.firstRetryDelay
        retryingSince = nil
    }

    private func connect(silently: Bool) async {
        guard !isBusy, !isConnecting else { return }
        isConnecting = true
        // The retry delay counts from the end of an attempt, however long it took.
        defer {
            isConnecting = false
            lastAttemptEnded = Date()
        }
        if !silently { connection = .connecting }
        do {
            let info = try await session.connect()
            deviceName = info.name
            isAndroid = info.isAndroid
            isShowingInstaller = false
            storages = info.storages
            selectedStorageID = info.storages.first?.id
            folderStack = []
            setEntries([])
            lastFailure = nil
            resetRetry()
            connection = .connected
            await reload()
        } catch {
            let mtpError = error as? MTPError ?? .cannotOpen
            Log.debug("BrowserModel.connect: \(error)")
            if retryingSince == nil {
                retryingSince = Date()
            } else {
                retryDelay = min(retryDelay * 2, Self.maxRetryDelay)
            }
            // Every failure must leave .connecting, or the window spins forever with no button.
            dropDevice(showing: mtpError)
        }
    }

    private func dropDevice(showing error: MTPError) {
        Task { await session.disconnect() }
        isAndroid = false
        isShowingInstaller = false
        storages = []
        selectedStorageID = nil
        folderStack = []
        setEntries([])
        lastFailure = error
        connection = .failed(error.userMessage)
    }

    // MARK: - Browsing

    func selectStorage(_ id: UInt32) {
        guard !isBusy else { return }
        if isShowingInstaller {
            isShowingInstaller = false
            // Back to the same storage: keep the folder the user was in.
            if id == selectedStorageID { return }
        }
        guard id != selectedStorageID else { return }
        selectedStorageID = id
        folderStack = []
        navigated()
    }

    func open(_ entry: MTPEntry) {
        guard entry.isFolder, !isBusy, entries.contains(entry) else { return }
        folderStack.append(entry)
        navigated()
    }

    func goUp() {
        guard !folderStack.isEmpty, !isBusy else { return }
        folderStack.removeLast()
        navigated()
    }

    /// Jumps to a path-bar level; 0 is the storage root.
    func goTo(depth: Int) {
        guard depth < folderStack.count, !isBusy else { return }
        folderStack.removeLast(folderStack.count - depth)
        navigated()
    }

    /// Old rows must disappear at once: acting on them after the location changed
    /// would target objects in the folder the user just left.
    private func navigated() {
        setEntries([])
        // Set before the reload task runs, so "Folder is empty" never flashes in between.
        isLoading = true
        Task { await reload() }
    }

    func reload() async {
        guard isConnected, let location = currentLocation else {
            setEntries([])
            isLoading = false
            return
        }
        // Only the newest reload may clear the spinner; quick clicks start several.
        reloadGeneration += 1
        let generation = reloadGeneration
        isLoading = true
        defer { if generation == reloadGeneration { isLoading = false } }
        do {
            let listed = try await session.list(location)
            // The user may have moved on while the device answered.
            if currentLocation == location { setEntries(listed) }
        } catch {
            if currentLocation == location { setEntries([]) }
            handle(error)
        }
    }

    private func setEntries(_ list: [MTPEntry]) {
        entries = list.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func showInstaller() {
        guard isAndroid, !isBusy else { return }
        isShowingInstaller = true
    }

    // MARK: - Install

    /// Only the APK install tab calls this; a drop on a storage always copies.
    func installAPKs(_ urls: [URL]) {
        guard canModify, isShowingInstaller else { return }
        let apks = urls.filter(Self.isAPK)
        guard !apks.isEmpty else {
            alertMessage = L.installOnlyAPK
            return
        }
        install(apks)
    }

    nonisolated private static func isAPK(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "apk"
            && (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }

    /// Installs one by one over ADB and stops at the first failure.
    private func install(_ apks: [URL]) {
        let sizes = apks.map(Self.fileSize)
        beginTransfer(TransferProgress(
            direction: .install, totalBytes: sizes.reduce(0, +), fileCount: apks.count, startedAt: Date()))
        let onPhase: @Sendable (InstallPhase) -> Void = { phase in
            Task { @MainActor in self.setInstallPhase(phase) }
        }

        Task {
            var installed: [String] = []
            var failure: ADBError?
            do {
                guard let location = await session.usbLocation() else { throw ADBError.notFound }
                let key = try await loadADBKey()
                let handshake = ProgressSink { _, _ in }
                activeSink = handshake
                if cancelRequested { throw ADBError.cancelled }
                try await adb.open(at: location, key: key, cancel: handshake, phase: onPhase)
                for (url, size) in zip(apks, sizes) {
                    let sink = try startFile(named: url.lastPathComponent)
                    try await adb.install(apkAt: url, cancel: sink, phase: onPhase)
                    finishFile(bytes: size)
                    installed.append(url.lastPathComponent)
                }
            } catch let error as ADBError {
                failure = error
            } catch MTPError.cancelled {
                // startFile throws this once the user pressed Cancel.
                failure = .cancelled
            } catch {
                Log.debug("BrowserModel.install: unexpected \(error)")
                failure = .keyUnavailable
            }
            await adb.close()

            transfer = nil
            activeSink = nil
            cancelRequested = false
            finishOperation()

            if let failure {
                Log.debug("BrowserModel.install: \(failure)")
                if failure != .cancelled {
                    var message = failure.userMessage
                    if !installed.isEmpty { message += "\n\n" + L.installAlsoDone(installed.joined(separator: ", ")) }
                    alertMessage = message
                }
            } else {
                notice = installed.count == 1 ? L.installDoneOne(installed[0]) : L.installDoneMany(installed.count)
            }
        }
    }

    private func loadADBKey() async throws -> ADBKey {
        if let adbKey { return adbKey }
        let key = try await Task.detached { try ADBKey.loadOrCreate() }.value
        adbKey = key
        return key
    }

    private func setInstallPhase(_ phase: InstallPhase) {
        guard var progress = transfer, progress.direction == .install else { return }
        progress.phase = phase
        transfer = progress
    }

    // MARK: - Upload

    func upload(_ urls: [URL]) {
        guard canModify, let destination = currentLocation, !urls.isEmpty else { return }
        let freeBytes = selectedStorage?.freeBytes ?? 0
        isBusy = true

        Task {
            do {
                let items = try await Task.detached { try urls.compactMap(Self.makeUploadItem) }.value
                guard !items.isEmpty else { return finishOperation() }

                let needed = items.reduce(0) { $0 + $1.byteCount }
                // Free space 0 means the device did not say; let it try.
                if freeBytes > 0, needed > freeBytes {
                    throw MTPError.notEnoughSpace(needed: needed, free: freeBytes)
                }

                // Clashes come from the device itself, never from rows on screen.
                let existing = try await session.list(destination)
                let names = Set(existing.map(\.name))
                let clashes = items.map(\.url.lastPathComponent).filter(names.contains)
                if clashes.isEmpty {
                    await runUpload(items, to: destination, existing: existing, policy: .skip)
                } else {
                    // Stays busy while the dialog is up; resolveConflict ends it.
                    pendingConflict = UploadConflict(
                        items: items, destination: destination, existing: existing, conflictingNames: clashes)
                }
            } catch {
                handle(error)
                finishOperation()
            }
        }
    }

    /// The dialog can close without any button (Esc, clicking away); the upload is
    /// then cancelled, or the busy flag would never clear.
    func dismissConflict() {
        guard let conflict = pendingConflict else { return }
        resolveConflict(conflict, with: nil)
    }

    func resolveConflict(_ conflict: UploadConflict, with policy: ConflictPolicy?) {
        pendingConflict = nil
        guard let policy, isConnected else {
            finishOperation()
            return
        }
        Task { await runUpload(conflict.items, to: conflict.destination, existing: conflict.existing, policy: policy) }
    }

    private func runUpload(_ items: [UploadItem], to destination: MTPLocation,
                           existing: [MTPEntry], policy: ConflictPolicy) async {
        beginTransfer(TransferProgress(
            direction: .toDevice,
            totalBytes: items.reduce(0) { $0 + $1.byteCount },
            fileCount: items.reduce(0) { $0 + $1.fileCount },
            startedAt: Date()))
        do {
            var known = existing
            for item in items {
                try await send(item, to: destination, existing: &known, policy: policy)
            }
        } catch {
            handle(error)
        }
        await endTransfer()
    }

    /// `existing` is the destination's listing, kept current as objects are added,
    /// so two dropped files with the same name do not both land in one folder.
    private func send(_ item: UploadItem, to location: MTPLocation,
                      existing: inout [MTPEntry], policy: ConflictPolicy) async throws {
        let name = item.url.lastPathComponent
        let clash = existing.first { $0.name == name }

        guard item.isDirectory else {
            if let clash {
                // A folder never gets replaced by a file, whatever the policy.
                guard !clash.isFolder, policy == .replace else {
                    skip(bytes: item.byteCount)
                    return
                }
                if cancelRequested { throw MTPError.cancelled }
                try await session.delete(objectID: clash.id)
                existing.removeAll { $0.id == clash.id }
            }
            let newID = try await sendFile(item.url, to: location)
            existing.append(MTPEntry(id: newID, storageID: location.storageID, name: name,
                                     size: item.byteCount, modified: Date(), isFolder: false))
            return
        }

        let folderID: UInt32
        var childExisting: [MTPEntry]
        if let clash, clash.isFolder {
            // Same-named folder: merge into it and apply the policy file by file.
            folderID = clash.id
            childExisting = try await session.list(MTPLocation(storageID: location.storageID, folderID: folderID))
        } else if clash != nil {
            skip(bytes: item.byteCount)
            return
        } else {
            folderID = try await session.createFolder(named: name, in: location)
            existing.append(MTPEntry(id: folderID, storageID: location.storageID, name: name,
                                     size: 0, modified: Date(), isFolder: true))
            childExisting = []
        }

        let child = MTPLocation(storageID: location.storageID, folderID: folderID)
        for content in try Self.visibleContents(of: item.url) {
            try await send(content, to: child, existing: &childExisting, policy: policy)
        }
    }

    private func sendFile(_ url: URL, to location: MTPLocation) async throws -> UInt32 {
        let sink = try startFile(named: url.lastPathComponent)
        let newID = try await session.upload(fileAt: url, to: location, progress: sink)
        finishFile(bytes: Self.fileSize(url))
        return newID
    }

    // MARK: - Download

    func download(_ ids: Set<UInt32>) {
        guard canModify, let location = currentLocation else { return }
        let picked = entries.filter { ids.contains($0.id) }
        guard !picked.isEmpty else { return }

        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L.downloadPanelPrompt
        panel.message = L.downloadPanelMessage(picked.count == 1 ? picked[0].name : L.itemsShort(picked.count))
        guard panel.runModal() == .OK, let folder = panel.url, canModify else { return }

        // Sheet goes up right away; totals are filled in once folders are walked.
        beginTransfer(TransferProgress(direction: .toMac, totalBytes: 0, fileCount: 0, startedAt: Date()))
        Task {
            do {
                var plan: [(entry: MTPEntry, folder: URL)] = []
                try await collectDownloads(picked, into: folder, storageID: location.storageID, plan: &plan)
                if cancelRequested { throw MTPError.cancelled }
                transfer = TransferProgress(
                    direction: .toMac,
                    totalBytes: plan.reduce(0) { $0 + $1.entry.size },
                    fileCount: plan.count,
                    startedAt: Date())
                for step in plan {
                    let sink = try startFile(named: step.entry.name)
                    try await session.download(objectID: step.entry.id, name: step.entry.name,
                                               into: step.folder, progress: sink)
                    finishFile(bytes: step.entry.size)
                }
            } catch {
                handle(error)
            }
            await endTransfer()
        }
    }

    /// Walks folders on the device first so the progress bar knows the real total.
    /// Each device folder becomes a new Mac folder; existing ones are never reused.
    private func collectDownloads(_ items: [MTPEntry], into folder: URL, storageID: UInt32,
                                  plan: inout [(entry: MTPEntry, folder: URL)]) async throws {
        for item in items {
            if cancelRequested { throw MTPError.cancelled }
            if item.isFolder {
                let target = try LocalFiles.createUniqueDirectory(named: item.name, in: folder)
                let children = try await session.list(MTPLocation(storageID: storageID, folderID: item.id))
                try await collectDownloads(children, into: target, storageID: storageID, plan: &plan)
            } else {
                plan.append((item, folder))
            }
        }
    }

    // MARK: - Folder and delete

    func createFolder(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canModify, let location = currentLocation, !name.isEmpty else { return }
        guard !name.contains("/") else {
            alertMessage = L.folderNameHasSlash
            return
        }
        guard !entries.contains(where: { $0.name == name }) else {
            alertMessage = L.folderNameTaken(name)
            return
        }
        isBusy = true
        Task {
            do {
                _ = try await session.createFolder(named: name, in: location)
            } catch {
                handle(error)
            }
            finishOperation()
            await reload()
        }
    }

    func delete(_ ids: Set<UInt32>) {
        guard canModify, let location = currentLocation else { return }
        let picked = entries.filter { ids.contains($0.id) }
        guard !picked.isEmpty else { return }
        isBusy = true
        Task {
            do {
                for entry in picked {
                    try await deleteRecursively(entry, storageID: location.storageID)
                }
            } catch {
                handle(error)
            }
            finishOperation()
            await reload()
            await refreshStorages()
        }
    }

    // Some devices refuse to delete a folder that still has files in it.
    private func deleteRecursively(_ entry: MTPEntry, storageID: UInt32) async throws {
        if entry.isFolder {
            let children = try await session.list(MTPLocation(storageID: storageID, folderID: entry.id))
            for child in children {
                try await deleteRecursively(child, storageID: storageID)
            }
        }
        try await session.delete(objectID: entry.id)
    }

    // MARK: - Transfer bookkeeping

    func cancelTransfer() {
        cancelRequested = true
        activeSink?.cancel()
    }

    private func beginTransfer(_ progress: TransferProgress) {
        isBusy = true
        cancelRequested = false
        transfer = progress
    }

    private func startFile(named name: String) throws -> ProgressSink {
        if cancelRequested { throw MTPError.cancelled }
        guard var progress = transfer else { throw MTPError.cancelled }
        progress.fileIndex += 1
        progress.currentName = name
        progress.currentFileBytes = 0
        transfer = progress

        let fileIndex = progress.fileIndex
        let sink = ProgressSink { sent, _ in
            Task { @MainActor in self.updateCurrentFile(index: fileIndex, sent: sent) }
        }
        activeSink = sink
        return sink
    }

    private func updateCurrentFile(index: Int, sent: UInt64) {
        // Updates hop to the main actor asynchronously; drop ones from a finished file.
        guard var progress = transfer, progress.fileIndex == index, sent >= progress.currentFileBytes else { return }
        progress.currentFileBytes = sent
        transfer = progress
    }

    private func finishFile(bytes: UInt64) {
        guard var progress = transfer else { return }
        progress.completedBytes += bytes
        progress.currentFileBytes = 0
        transfer = progress
    }

    private func skip(bytes: UInt64) {
        guard var progress = transfer else { return }
        progress.completedBytes += bytes
        transfer = progress
    }

    private func endTransfer() async {
        transfer = nil
        activeSink = nil
        cancelRequested = false
        finishOperation()
        await reload()
        await refreshStorages()
    }

    private func finishOperation() {
        isBusy = false
    }

    private func refreshStorages() async {
        guard isConnected else { return }
        do {
            storages = try await session.refreshStorages()
        } catch {
            handle(error)
        }
    }

    private func handle(_ error: Error) {
        let mtpError = error as? MTPError ?? .operationFailed(.other)
        Log.debug("BrowserModel: \(mtpError) from \(error)")
        switch mtpError {
        case .cancelled:
            break
        case .noDevice, .cannotOpen, .deviceLocked, .disconnected, .notConnected:
            dropDevice(showing: mtpError)
        case .operationFailed, .localFile, .storageFull, .notEnoughSpace:
            alertMessage = mtpError.userMessage
        }
    }

    // MARK: - Local files

    /// Only regular files and real folders. Symlinks, FIFOs and devices are skipped
    /// so nothing can block the USB queue or loop forever.
    nonisolated private static func makeUploadItem(_ url: URL) throws -> UploadItem? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        let values = try? url.resourceValues(forKeys: keys)
        if values?.isRegularFile == true {
            return UploadItem(url: url, isDirectory: false, byteCount: UInt64(values?.fileSize ?? 0), fileCount: 1)
        }
        guard values?.isDirectory == true, values?.isSymbolicLink != true else { return nil }

        var bytes: UInt64 = 0
        var files = 0
        var failure: URL?
        let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
        ) { failedURL, error in
            Log.debug("BrowserModel.makeUploadItem: cannot read \(failedURL.path): \(error)")
            failure = failedURL
            return false
        }
        while let child = enumerator?.nextObject() as? URL {
            let childValues = try? child.resourceValues(forKeys: keys)
            guard childValues?.isRegularFile == true else { continue }
            bytes += UInt64(childValues?.fileSize ?? 0)
            files += 1
        }
        if let failure { throw MTPError.localFile(path: failure.lastPathComponent) }
        return UploadItem(url: url, isDirectory: true, byteCount: bytes, fileCount: files)
    }

    /// Throws instead of returning nothing, so an unreadable folder is reported
    /// rather than uploaded as an empty one.
    nonisolated private static func visibleContents(of folder: URL) throws -> [UploadItem] {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey], options: [.skipsHiddenFiles])
        } catch {
            Log.debug("BrowserModel.visibleContents: cannot list \(folder.path): \(error)")
            throw MTPError.localFile(path: folder.lastPathComponent)
        }
        return try urls.compactMap(makeUploadItem)
    }

    nonisolated private static func fileSize(_ url: URL) -> UInt64 {
        UInt64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }
}
