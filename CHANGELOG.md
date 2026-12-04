# Changelog

Technical log for developers. Newest date first.

## 1.0.0 (2026-12-04)

First public release: DMG signed with Developer ID, notarized by Apple, on GitHub Releases. Bundle ID `com.baokb.kbtransfer`.


### Added
- Android phone support, confirmed on a REDMI Note 15: it connects, browses, and copying Mac to Android works. `MTP/MTPSession.swift` flags a device as Android when its MTP vendor extensions list `android.com`; `MTP/Models.swift` carries that as `DeviceInfo.isAndroid` and `BrowserModel` exposes it.
- "Cài APK" tab, shown only for Android devices (`Views/StorageTabs.swift`, `Views/InstallerView.swift`). Dropping .apk files on it, or "Chọn file APK…", installs straight onto the phone and leaves no file there. A drop on a storage tab always copies.
- ADB-over-USB client written from scratch in `Sources/KBAndroidTransfer/ADB/`:
  - `ADBKey.swift`: RSA key at `~/Library/Application Support/KBAndroidTransfer/adbkey`, created only when missing, folder 0700, file 0600.
  - `ADBTransport.swift`: claims the phone's ADB interface through libusb.
  - `ADBSession.swift`: streams the APK into `cmd package install -r -S <size>` (Android 7+).
  - `ADBError.swift`: error cases with the Vietnamese and English messages in `Support/Strings.swift`.
  - Only the device MTP is browsing is opened (bus/address match). The ADB code was reviewed and hardened the same day: the key is never overwritten, writes have deadlines, phone output is capped.
- `Sources/CLibUSB` system-library target (`Package.swift`, `module.modulemap`, `shim.h`) so Swift can call libusb directly, next to the existing `CLibMTP`.
- Toolbar button "Tải về Mac" in `Views/ContentView.swift`, calling the same `model.download` as the context menu and double-click. Built, not yet tried by hand.
- Install progress: `Browser/TransferProgress.swift` has an `install` direction and an install phase (connecting, waiting for approval on the phone, installing); `Views/TransferSheet.swift` shows the matching text and disables Cancel once Android is finishing the install.
- Confirmed working by the owner: Nintendo Switch install of .nsp/.xci through DBI (`rootHandle` 0xFFFFFFFF in `MTPSession.swift`).

### Changed
- `scripts/build-deps.sh` now rewrites the `prefix=` line of the `.pc` files in `build/deps` when the stamp matches but the project folder has moved (the files hold an absolute path).
- `Browser/BrowserModel.swift` handles drops and installs; the earlier Option-drop-to-install rule was replaced by the dedicated tab the same day. `Views/Metrics.swift` gained the installer icon size.
- `README.md` documents the APK tab, its requirements and limits.

### Notes
- Install needs Android 7+, USB debugging (Xiaomi: also Install via USB), and Android Studio's adb server stopped. Single .apk only.
