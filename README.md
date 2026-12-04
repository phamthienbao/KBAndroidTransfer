# KBAndroidTransfer

App chép file giữa Mac chip M (Apple Silicon) và điện thoại Android, hoặc bất kỳ thiết bị MTP nào. Cách dùng y như Android File Transfer: cắm cáp, kéo thả là xong. Thêm cái AFT không có: cài file APK thẳng lên điện thoại.

*English summary at the bottom.*

## Tải về

Tải file `.dmg` mới nhất ở mục [Releases](https://github.com/phamthienbao/KBAndroidTransfer/releases), mở ra rồi kéo KBAndroidTransfer vào thư mục Applications. App đã được Apple notarize nên mở được ngay. Cần Mac chip M và macOS 14 trở lên.

## Vì sao có app này

Mình xài Android File Transfer (AFT) của Google nhiều năm, quen với cái giao diện đơn giản của nó. Nhưng AFT đang tới ngày hết dùng được:

- **AFT chỉ có bản cho chip Intel.** Trên Mac chip M nó phải chạy qua Rosetta 2. Apple đã báo macOS 27 là bản cuối hỗ trợ đầy đủ Rosetta cho app Intel ([Apple Developer](https://developer.apple.com/news/?id=w5ngl9k2)). Tới macOS sau đó, AFT nhiều khả năng không mở được nữa.
- **Google đã ngừng cập nhật AFT** và ẩn trang tải của nó trên android.com ([9to5Google](https://9to5google.com/2024/02/16/android-file-transfer-mac-hidden/)). Không có dấu hiệu sẽ có bản cho chip M.
- AFT không cài được APK, không có tiếng Việt.

Nên mình viết lại một app giữ đúng tinh thần đó: mở ra là thấy file, kéo vào là chép, không quảng cáo, không tài khoản, không cần cài thêm gì.

## Tính năng

- **Chạy native trên chip M,** từ macOS 14 trở lên. Không cần Rosetta.
- **Đơn giản như AFT:** cắm cáp là app tự nhận máy, mỗi bộ nhớ (máy, thẻ SD) là một tab. Kéo file hoặc thư mục từ Finder thả vào để chép sang máy; bấm đúp file, hoặc chọn rồi bấm nút **Tải về Mac**, để lấy về.
- **Cài APK bằng kéo thả.** Máy Android có thêm tab **Cài APK**: thả file .apk vào là app cài thẳng lên điện thoại. Không để lại file rác trên máy, file trên Mac giữ nguyên. Kéo APK vào tab bộ nhớ thì chỉ chép file như thường.
- **Báo lỗi dễ hiểu.** Khi cài APK hỏng, app nói rõ lý do: máy đã có bản mới hơn, app cũ khác chữ ký, APK không hợp chip, Xiaomi chặn cài qua USB… kèm việc cần làm tiếp.
- **Chép an toàn:** trùng tên thì hỏi thay thế hay bỏ qua; huỷ giữa chừng thì xoá file dở; báo trước khi bộ nhớ không đủ chỗ.
- **Giao diện macOS thật:** icon file của Finder, thanh đường dẫn bấm được, Liquid Glass trên macOS 26 trở lên.
- **Tiếng Việt và tiếng Anh,** tự theo ngôn ngữ của máy.
- Chạy được với các thiết bị MTP khác ngoài Android, ví dụ Nintendo Switch chạy DBI: kéo file .nsp/.xci vào là DBI tự cài.

## Cài APK: cần chuẩn bị gì

1. Trên điện thoại vào **Cài đặt › Tuỳ chọn nhà phát triển**, bật **Gỡ lỗi USB**. Máy Xiaomi/Redmi/POCO bật thêm **Cài đặt qua USB**.
2. Nếu Mac đang mở Android Studio hoặc có chạy `adb`, tắt nó đi (hoặc chạy `adb kill-server`), vì adb sẽ giữ kết nối gỡ lỗi.
3. Lần đầu thả APK, điện thoại hỏi có cho phép Mac này không: tích **Luôn cho phép** rồi bấm **Cho phép**.

App tự nói chuyện với điện thoại qua USB, không cần cài adb hay Android SDK.

## Phím tắt

- ⌘↑ lên thư mục cha, ⌘R đọc lại, phím Delete để xoá (có hỏi lại).
- Máy không phản hồi thì bấm **Kết nối lại** trên thanh công cụ.

## Giới hạn

- Trong lúc app mở máy, Photos và Image Capture sẽ không thấy máy đó. App phải tắt tiến trình `ptpcamerad` của macOS vì nó giành kết nối USB.
- Cắm nhiều máy cùng lúc thì app mở máy đầu tiên tìm thấy.
- Chưa kéo file từ cửa sổ app ra Finder được; dùng **Tải về Mac**.
- Cài APK cần Android 7 trở lên và chỉ nhận file .apk đơn (chưa nhận .apks/.xapk).

## Build từ mã nguồn

Cần Xcode và pkg-config (`brew install pkg-config`).

```bash
./scripts/make-app.sh
```

Lần đầu script tự tải mã nguồn libusb và libmtp, kiểm SHA-256 rồi build cho macOS 14 vào `build/deps`. App ra ở `build/KBAndroidTransfer.app`, ký ad hoc nên chỉ chạy trên máy build. Cấu hình (bundle ID, phiên bản, chứng chỉ) nằm ở `scripts/config.sh`.

### Làm bản DMG để chia sẻ

Cần tài khoản Apple Developer. Làm một lần:

1. Tạo chứng chỉ **Developer ID Application**: Xcode › Settings › Accounts › Manage Certificates › nút + › Developer ID Application.
2. Lưu thông tin notarize vào Keychain (dùng app-specific password tạo ở account.apple.com):

```bash
xcrun notarytool store-credentials kb-notary --apple-id <email> --team-id <TEAMID>
```

Mỗi lần phát hành (nhớ tăng `VERSION`/`BUILD_NUMBER` trong `config.sh`):

```bash
SIGN_IDENTITY="Developer ID Application: Tên (TEAMID)" NOTARY_PROFILE=kb-notary ./scripts/release.sh
```

Kết quả là `build/KBAndroidTransfer-<phiên bản>.dmg`, đã ký, notarize và staple.

### Các script

- `scripts/make-app.sh`: build app, đóng thư viện, icon, bản dịch, giấy phép, rồi ký.
- `scripts/release.sh`: gọi `make-app.sh` với Developer ID, làm DMG, notarize.
- `scripts/build-deps.sh`: build libusb và libmtp (`--force` để build lại).
- `scripts/check-strings.sh`: kiểm bản tiếng Anh có đủ mọi câu trong `Strings.swift`.
- `scripts/make-icon.swift`: vẽ lại `Resources/AppIcon.icns`.

## Giấy phép

Mã của app theo giấy phép MIT, xem [LICENSE](LICENSE). Hai thư viện đi kèm có giấy phép riêng, ghi ở mục dưới.

## Thư viện dùng

Phần MTP dùng [libmtp](https://github.com/libmtp/libmtp), phần USB dùng [libusb](https://libusb.info), cả hai theo giấy phép GNU LGPL 2.1 trở lên. App liên kết động với chúng trong `Contents/Frameworks`, kèm giấy phép ở `Contents/Resources/Licenses`. Muốn thay bằng bản khác thì thay file dylib rồi ký lại app. Phần cài APK là mã tự viết theo giao thức ADB công khai, không dùng mã của Android SDK.

---

## English summary

KBAndroidTransfer is a native Apple Silicon replacement for Google's Android File Transfer, which is Intel-only, no longer updated by Google (its download page is hidden), and depends on Rosetta 2. Apple has said macOS 27 is the last release with full Rosetta support for Intel apps.

- Drag and drop files between your Mac and an Android phone (or any MTP device), one tab per storage, like the original.
- **Install APKs by dropping them on the "Install APK" tab.** The app speaks ADB over USB itself, with no adb or Android SDK needed. Requires USB debugging on the phone (Xiaomi: also "Install via USB").
- Clear error messages, safe copies (ask on name clashes, clean up on cancel, free-space check), Finder icons, Liquid Glass on macOS 26+.
- Vietnamese and English UI. macOS 14 or later.

Download the notarized DMG from [Releases](https://github.com/phamthienbao/KBAndroidTransfer/releases) (Apple Silicon, macOS 14+). Build with `./scripts/make-app.sh` (needs Xcode and `pkg-config`). MIT licensed; the bundled libmtp and libusb are LGPL 2.1+.
