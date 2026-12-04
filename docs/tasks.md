# Tasks

Last updated 2026-12-04.

## Done
- [x] MTP browsing: storage tabs, path bar, Finder icons, glass UI, drag-drop copy to device, download, new folder, delete, conflict dialog.
- [x] Switch: DBI install of .nsp/.xci works, via rootHandle 0xFFFFFFFF (confirmed by owner).
- [x] libmtp 1.1.23 and libusb 1.0.30 built from source by `scripts/build-deps.sh`, bundled in `Contents/Frameworks`.
- [x] Vietnamese default strings (`Support/Strings.swift`) and English table (`Resources/en.lproj/Localizable.strings`), checked by `scripts/check-strings.sh`.
- [x] (2026-12-04) Android phone (REDMI Note 15) connects and browses; copy Mac to Android works.
- [x] (2026-12-04) "Cài APK" tab for Android devices; APK install over hand-written ADB-over-USB works ("đã cài thành công", confirmed by owner).
- [x] (2026-12-04) Review of the ADB code; serious findings fixed.
- [x] (2026-12-04) `build-deps.sh` survives a moved project folder.
- [x] (2026-12-04) README documents the APK tab.

## To do
- [ ] Try the toolbar "Tải về Mac" button on a real device (built, never used).
- [ ] Try cancelling during an APK install on a device (adbd behaviour on cancel unverified).
- [ ] Check install failure messages on a device (restricted by Xiaomi, USB debugging off, Android older than 7, adb server running).
- [ ] Run Developer ID signing and notarization once (`scripts/release.sh`); not run yet.
- [ ] Replace the placeholder `BUNDLE_ID` `com.kb.KBAndroidTransfer` in `scripts/config.sh` before any public release (it must not change afterwards).
- [ ] Test under the App Store sandbox; untested, and `killall ptpcamerad` will likely not work there.
- [ ] Support .apks and .xapk bundles (only single .apk today).
- [ ] Verify ZLP handling on Android 7 and 8 devices.

## Known limits
See "Giới hạn" in `README.md`.
