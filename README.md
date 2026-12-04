# KBAndroidTransfer

English · [Tiếng Việt](#tiếng-việt)

A small Mac app for moving files between an Apple Silicon Mac and an Android phone over USB. It works the way Android File Transfer did: plug in the cable, the phone shows up, drag files in and out. It can also install APK files straight onto the phone, which Android File Transfer never could.

## Download

Grab the latest `.dmg` from [Releases](https://github.com/phamthienbao/KBAndroidTransfer/releases), open it and drag KBAndroidTransfer into Applications. The app is signed and notarized by Apple, so it opens without a Gatekeeper warning. You need an Apple Silicon Mac on macOS 14 or later.

## Why this exists

For years the standard answer to "how do I get photos off my Android phone on a Mac" was Google's Android File Transfer. That answer is running out of time.

Android File Transfer was only ever built for Intel Macs. On Apple Silicon it runs through Rosetta 2, and Apple has said macOS 27 is the last version with full Rosetta support for Intel apps ([Apple Developer](https://developer.apple.com/news/?id=w5ngl9k2)). Google stopped updating the app a long time ago and has since hidden its download page on android.com ([9to5Google](https://9to5google.com/2024/02/16/android-file-transfer-mac-hidden/)), so a native version isn't coming.

I wanted the old app back, only native, a bit safer with files, and able to install the APKs I sideload all the time. So I wrote it.

## What it does

- Browses the phone's storage, with one tab per storage (internal memory, SD card). Folders open with a double click and the path bar at the top is clickable.
- Copies files and whole folders from Finder by drag and drop. To bring files back, double-click a file or select a few and press the "Save to Mac" button in the toolbar.
- Installs APKs. Android phones get an extra "Install APK" tab: drop an `.apk` there and the app installs it over USB, no adb or Android SDK required. Nothing is left behind on the phone and the file on your Mac is untouched. Dropping an APK into a storage tab just copies it, as you'd expect.
- Explains failures in plain words. If an install is refused, you're told why (a newer version is already installed, the old app was signed with a different key, the APK doesn't match the phone's CPU, Xiaomi is blocking installs over USB) and what to try next.
- Handles copies carefully. It asks before replacing a file with the same name, deletes the half-written file if you cancel, and checks free space before it starts.
- Looks like a Mac app: Finder file icons, keyboard shortcuts, Liquid Glass on macOS 26 and later.
- Speaks English and Vietnamese, following your system language.
- Works with other MTP devices too. A Nintendo Switch running DBI is one example: drop `.nsp` or `.xci` files on it and DBI installs them.

## Installing APKs

1. On the phone, open Settings › Developer options and turn on USB debugging. On Xiaomi, Redmi and POCO phones also turn on "Install via USB".
2. If Android Studio is open or an `adb` server is running on the Mac, stop it (`adb kill-server`). Only one program can hold the phone's debugging connection at a time.
3. The first time you drop an APK, the phone asks whether to trust this Mac. Tick "Always allow from this computer" and tap Allow.

Installing needs Android 7 or later and takes single `.apk` files. Split bundles (`.apks`, `.xapk`) aren't supported yet.

## Shortcuts

- ⌘↑ goes to the parent folder, ⌘R reloads, Delete removes the selection after asking.
- If the phone stops responding, press Reconnect in the toolbar.

## Known limits

- While the app has a device open, Photos and Image Capture can't see it. macOS runs a background process (`ptpcamerad`) that grabs the USB connection, and the app has to stop it.
- With several devices plugged in, the app opens the first one it finds.
- You can't drag files out of the app window into Finder yet. Use "Save to Mac" instead.

## Building from source

You need Xcode and pkg-config (`brew install pkg-config`).

```bash
./scripts/make-app.sh
```

The first run downloads the libusb and libmtp sources, checks their SHA-256, and builds them for macOS 14 into `build/deps`. The app lands in `build/KBAndroidTransfer.app`, signed ad hoc, so it only runs on the Mac that built it. Bundle ID, version and signing identity live in `scripts/config.sh`.

### Making a DMG to share

This needs an Apple Developer account. Once:

1. Create a Developer ID Application certificate (Xcode › Settings › Accounts › Manage Certificates › + › Developer ID Application, or through the Certificates page on developer.apple.com).
2. Store your notarization credentials in the keychain, using an app-specific password from account.apple.com:

```bash
xcrun notarytool store-credentials kb-notary --apple-id <email> --team-id <TEAMID>
```

For each release, bump `VERSION` and `BUILD_NUMBER` in `config.sh`, then:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=kb-notary ./scripts/release.sh
```

You get `build/KBAndroidTransfer-<version>.dmg`, signed, notarized and stapled.

### Scripts

- `scripts/make-app.sh` builds the app, bundles the libraries, icon, translations and licenses, then signs it.
- `scripts/release.sh` runs `make-app.sh` with your Developer ID, builds the DMG and notarizes it.
- `scripts/build-deps.sh` builds libusb and libmtp (`--force` to rebuild).
- `scripts/check-strings.sh` checks the English strings file covers every string in `Strings.swift`.
- `scripts/make-icon.swift` redraws `Resources/AppIcon.icns`.

## License

The app's own code is MIT licensed, see [LICENSE](LICENSE).

It uses [libmtp](https://github.com/libmtp/libmtp) for MTP and [libusb](https://libusb.info) for USB, both under the GNU LGPL 2.1 or later. They're linked dynamically from `Contents/Frameworks`, with their licenses in `Contents/Resources/Licenses`; you can swap in your own build of either library and re-sign the app. The APK installer is original code written against the public ADB protocol and doesn't include any Android SDK code.

---

## Tiếng Việt

App chép file giữa Mac chip M và điện thoại Android qua cáp USB. Dùng y như Android File Transfer hồi trước: cắm cáp là thấy máy, kéo thả là chép. Thêm một thứ AFT chưa bao giờ làm được: cài file APK thẳng lên điện thoại.

### Tải về

Tải file `.dmg` mới nhất ở mục [Releases](https://github.com/phamthienbao/KBAndroidTransfer/releases), mở ra rồi kéo KBAndroidTransfer vào thư mục Applications. App đã được Apple notarize nên mở là chạy, không bị macOS chặn. Cần Mac chip M, macOS 14 trở lên.

### Vì sao có app này

Mình xài Android File Transfer (AFT) của Google nhiều năm, quen cái kiểu mở ra là thấy file của nó. Nhưng AFT sắp hết đường sống trên Mac:

- AFT chỉ có bản cho chip Intel, trên Mac chip M phải chạy nhờ Rosetta 2. Apple đã báo macOS 27 là bản cuối còn hỗ trợ đầy đủ Rosetta cho app Intel ([Apple Developer](https://developer.apple.com/news/?id=w5ngl9k2)), nên tới bản macOS sau đó AFT nhiều khả năng không mở được nữa.
- Google ngừng cập nhật AFT từ lâu và đã ẩn trang tải trên android.com ([9to5Google](https://9to5google.com/2024/02/16/android-file-transfer-mac-hidden/)). Không có dấu hiệu gì sẽ có bản cho chip M.
- AFT không cài được APK, cũng không có tiếng Việt.

Nên mình viết lại một app giữ đúng tinh thần AFT: không quảng cáo, không tài khoản, không cần cài thêm gì.

### Tính năng

- Mỗi bộ nhớ (bộ nhớ máy, thẻ SD) là một tab. Bấm đúp để mở thư mục, thanh đường dẫn phía trên bấm được.
- Kéo file hoặc cả thư mục từ Finder thả vào là chép sang máy. Muốn lấy về thì bấm đúp file, hoặc chọn vài file rồi bấm nút **Tải về Mac** trên thanh công cụ.
- Máy Android có thêm tab **Cài APK**: thả file `.apk` vào là app cài thẳng lên điện thoại qua USB, không cần adb hay Android SDK. Không để lại file rác trên điện thoại, file trên Mac giữ nguyên. Kéo APK vào tab bộ nhớ thì app chỉ chép file như thường.
- Cài hỏng thì app nói rõ vì sao: máy đã có bản mới hơn, app cũ khác chữ ký, APK không hợp chip, Xiaomi chặn cài qua USB… kèm việc nên làm tiếp.
- Trùng tên thì hỏi thay hay bỏ qua, huỷ giữa chừng thì xoá file chép dở, thiếu chỗ thì báo trước khi chép.
- Icon file lấy từ Finder, có phím tắt, Liquid Glass trên macOS 26 trở lên.
- Tiếng Việt và tiếng Anh, tự theo ngôn ngữ của máy.
- Chạy được cả với thiết bị MTP khác, ví dụ Nintendo Switch chạy DBI: thả file `.nsp`/`.xci` vào là DBI tự cài.

### Cài APK cần chuẩn bị gì

1. Trên điện thoại vào **Cài đặt › Tuỳ chọn nhà phát triển**, bật **Gỡ lỗi USB**. Máy Xiaomi/Redmi/POCO bật thêm **Cài đặt qua USB**.
2. Nếu Mac đang mở Android Studio hoặc có chạy `adb`, tắt đi (hoặc chạy `adb kill-server`), vì mỗi lúc chỉ một chương trình giữ được kết nối gỡ lỗi.
3. Lần đầu thả APK, điện thoại hỏi có tin Mac này không: tích **Luôn cho phép** rồi bấm **Cho phép**.

Cần Android 7 trở lên, và mới nhận file `.apk` đơn (chưa nhận `.apks`/`.xapk`).

### Phím tắt

- ⌘↑ lên thư mục cha, ⌘R đọc lại, phím Delete để xoá (có hỏi lại).
- Máy không phản hồi thì bấm **Kết nối lại** trên thanh công cụ.

### Giới hạn

- Trong lúc app đang mở máy, Photos và Image Capture sẽ không thấy máy đó, vì app phải tắt tiến trình `ptpcamerad` của macOS (nó giành kết nối USB).
- Cắm nhiều máy cùng lúc thì app mở máy đầu tiên tìm thấy.
- Chưa kéo file từ cửa sổ app ra Finder được, dùng nút **Tải về Mac**.

### Build từ mã nguồn

Cách build, làm DMG và các script ghi ở phần [Building from source](#building-from-source) phía trên. Ngắn gọn: cài Xcode và `pkg-config`, rồi chạy `./scripts/make-app.sh`.

### Giấy phép

Mã của app theo giấy phép MIT, xem [LICENSE](LICENSE). Hai thư viện đi kèm là libmtp và libusb theo giấy phép GNU LGPL 2.1 trở lên, liên kết động trong `Contents/Frameworks`. Phần cài APK là mã tự viết theo giao thức ADB công khai, không dùng mã của Android SDK.
