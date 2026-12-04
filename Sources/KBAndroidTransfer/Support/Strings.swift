import Foundation

/// Every piece of text the user sees. Vietnamese is the default value in code;
/// other languages live in Resources/<lang>.lproj/Localizable.strings under the same key.
///
/// EXTERNAL: keys must match Resources/en.lproj/Localizable.strings exactly;
/// scripts/check-strings.sh fails the build when one is missing.
enum L {
    private static func t(_ key: StaticString, _ value: String.LocalizationValue) -> String {
        String(localized: key, defaultValue: value)
    }

    private static func f(_ key: StaticString, _ value: String.LocalizationValue, _ args: String...) -> String {
        String(format: String(localized: key, defaultValue: value), arguments: args)
    }

    // MARK: Waiting screen

    static var waitingTitle: String { t("waiting.title", "Đang chờ máy cắm vào") }
    static var waitingMessage: String {
        t("waiting.message", "Cắm cáp USB và chọn chế độ Truyền tệp (MTP) trên điện thoại. App sẽ tự nhận máy.")
    }
    static var connectingTitle: String { t("connecting.title", "Đang mở máy…") }
    static var connectingMessage: String { t("connecting.message", "Chờ chút, đang đọc danh sách bộ nhớ trên máy.") }
    static var failedTitle: String { t("failed.title", "Chưa kết nối được") }
    static var reconnect: String { t("action.reconnect", "Kết nối lại") }
    static var reconnectHelp: String { t("help.reconnect", "Đóng rồi mở lại kết nối với máy, dùng khi máy không phản hồi") }

    // MARK: Browser

    static var columnName: String { t("column.name", "Tên") }
    static var columnModified: String { t("column.modified", "Ngày sửa") }
    static var columnSize: String { t("column.size", "Cỡ") }
    static func dropHere(_ folder: String) -> String { f("drop.here", "Thả để chép vào %@", folder) }
    static var emptyFolderTitle: String { t("empty.title", "Thư mục trống") }
    static var emptyFolderMessage: String { t("empty.message", "Kéo file từ Finder thả vào đây để chép sang máy.") }
    static var unnamed: String { t("entry.unnamed", "(không tên)") }
    static var genericDevice: String { t("device.generic", "Thiết bị MTP") }
    static func storageFallback(_ number: Int) -> String { f("storage.fallback", "Bộ nhớ %@", String(number)) }

    static func itemCount(_ count: Int) -> String {
        count == 1 ? t("status.items.one", "1 mục") : f("status.items.other", "%@ mục", String(count))
    }
    static func selectedCount(_ selected: Int, of total: Int) -> String {
        f("status.selected", "Đã chọn %@ / %@ mục", String(selected), String(total))
    }
    static func freeSpace(_ free: String, of capacity: String) -> String {
        f("status.free", "Còn trống %@ / %@", free, capacity)
    }

    // MARK: Toolbar and menus

    static var goUp: String { t("action.up", "Lên một cấp") }
    static var goUpHelp: String { t("help.up", "Lên thư mục cha (⌘↑)") }
    static var newFolder: String { t("action.newFolder", "Thư mục mới") }
    static var newFolderMenu: String { t("menu.newFolder", "Thư mục mới…") }
    static var newFolderHelp: String { t("help.newFolder", "Tạo thư mục mới ở đây") }
    static var folderNamePlaceholder: String { t("newFolder.placeholder", "Tên thư mục") }
    static var create: String { t("action.create", "Tạo") }
    static var upload: String { t("action.upload", "Chép file từ Mac") }
    static var uploadMenu: String { t("menu.upload", "Chép file từ Mac…") }
    static var uploadHelp: String { t("help.upload", "Chọn file trên Mac để chép vào thư mục này") }
    static var uploadPanelPrompt: String { t("panel.upload.prompt", "Chép sang máy") }
    static var reload: String { t("action.reload", "Tải lại") }
    static var reloadHelp: String { t("help.reload", "Đọc lại thư mục (⌘R)") }
    static var open: String { t("action.open", "Mở") }
    static var downloadMenu: String { t("menu.download", "Tải về Mac…") }
    static var download: String { t("action.download", "Tải về Mac") }
    static var downloadHelp: String { t("help.download", "Chọn mục trong danh sách rồi bấm để tải về Mac") }
    static var deleteMenu: String { t("menu.delete", "Xoá…") }
    static var delete: String { t("action.delete", "Xoá") }
    static var cancel: String { t("action.cancel", "Huỷ") }
    static var ok: String { t("action.ok", "OK") }

    // MARK: Dialogs

    static var errorTitle: String { t("error.title", "Chưa làm được") }
    static func deleteOneTitle(_ name: String) -> String { f("delete.title.one", "Xoá %@ khỏi máy?", name) }
    static func deleteManyTitle(_ count: Int) -> String { f("delete.title.other", "Xoá %@ mục khỏi máy?", String(count)) }
    static var deleteMessage: String { t("delete.message", "Xoá rồi là mất luôn trên máy, không lấy lại được.") }
    static var conflictOneTitle: String { t("conflict.title.one", "Ở đây đã có mục cùng tên") }
    static func conflictManyTitle(_ count: Int) -> String {
        f("conflict.title.other", "Ở đây đã có %@ mục cùng tên", String(count))
    }
    static func conflictMore(_ count: Int) -> String { f("conflict.more", "và %@ mục khác", String(count)) }
    static var conflictExplain: String {
        t("conflict.explain", "Thay thế sẽ xoá bản cũ trên máy rồi chép bản mới. Thư mục trùng tên thì được gộp lại.")
    }
    static var replace: String { t("action.replace", "Thay thế") }
    static var skipDuplicates: String { t("action.skip", "Bỏ qua file trùng") }
    static var folderNameHasSlash: String { t("newFolder.slash", "Tên thư mục không được có dấu /. Chọn tên khác nha.") }
    static func folderNameTaken(_ name: String) -> String {
        f("newFolder.taken", "Ở đây đã có mục tên %@. Chọn tên khác nha.", name)
    }
    static var downloadPanelPrompt: String { t("panel.download.prompt", "Lưu vào đây") }
    static func downloadPanelMessage(_ what: String) -> String {
        f("panel.download.message", "Chọn thư mục trên Mac để lưu %@.", what)
    }
    static func itemsShort(_ count: Int) -> String { f("items.short", "%@ mục", String(count)) }

    // MARK: Transfer

    static var transferToDevice: String { t("transfer.toDevice", "Đang chép sang máy") }
    static var transferToMac: String { t("transfer.toMac", "Đang tải về Mac") }
    static var transferPreparing: String { t("transfer.preparing", "Đang chuẩn bị…") }
    static var transferScanning: String { t("transfer.scanning", "Đang đọc danh sách file trên máy…") }
    static var transferStopping: String { t("transfer.stopping", "Đang dừng…") }
    static func fileOf(_ index: Int, _ count: Int) -> String {
        f("transfer.fileOf", "file %@/%@", String(index), String(count))
    }
    static func perSecond(_ amount: String) -> String { f("transfer.speed", "%@/giây", amount) }

    // MARK: Quit

    static var quitTitle: String { t("quit.title", "Đang chép file dở") }
    static var quitMessage: String {
        t("quit.message", "Thoát bây giờ thì file đang chép sẽ bị hỏng, phải chép lại từ đầu. Thoát luôn không?")
    }
    static var quitStay: String { t("quit.stay", "Ở lại") }
    static var quitAnyway: String { t("quit.anyway", "Thoát luôn") }

    // MARK: Errors

    static var errorNoDevice: String {
        t("error.noDevice", "Chưa thấy máy nào cắm vào. Cắm cáp, chọn chế độ Truyền tệp (MTP) trên điện thoại rồi chờ vài giây.")
    }
    static var errorCannotOpen: String {
        t("error.cannotOpen", "Thấy máy rồi nhưng chưa mở được. Thường do Photos hoặc Image Capture đang giữ máy: tắt hai app đó, rút cáp ra cắm lại, rồi bấm Kết nối lại.")
    }
    static var errorLocked: String {
        t("error.locked", "Đã thấy máy nhưng chưa đọc được bộ nhớ. Mở khoá điện thoại và chọn Truyền tệp (MTP) ở thông báo USB; app sẽ tự thử lại.")
    }
    static var errorNotConnected: String { t("error.notConnected", "Máy chưa được kết nối. Bấm Kết nối lại để thử.") }
    static var errorDisconnected: String {
        t("error.disconnected", "Máy vừa bị ngắt. Kiểm tra cáp và chế độ Truyền tệp (MTP) trên máy, rồi bấm Kết nối lại.")
    }
    static var errorCancelled: String { t("error.cancelled", "Đã huỷ chép file.") }
    static var errorStorageFull: String {
        t("error.storageFull", "Bộ nhớ trên máy đã đầy. Xoá bớt file trên máy hoặc chọn bộ nhớ khác rồi chép lại.")
    }
    static func errorNotEnoughSpace(_ needed: String, _ free: String) -> String {
        f("error.notEnoughSpace", "Cần %@ nhưng bộ nhớ này chỉ còn %@. Xoá bớt file trên máy hoặc chọn bộ nhớ khác.", needed, free)
    }
    static func errorLocalFile(_ name: String) -> String {
        f("error.localFile", "Không đọc hoặc ghi được file %@ trên Mac. Kiểm tra file còn đó và Mac còn đủ chỗ trống.", name)
    }
    static var retryHint: String { t("error.retryHint", "Thử lại lần nữa; nếu vẫn lỗi thì rút cáp ra cắm lại.") }
    static var failReadFolder: String { t("fail.readFolder", "Không đọc được thư mục này.") }
    static var failReadStorages: String { t("fail.readStorages", "Không đọc được danh sách bộ nhớ trên máy.") }
    static func failCreateFolder(_ name: String) -> String { f("fail.createFolder", "Không tạo được thư mục %@.", name) }
    static var failDelete: String { t("fail.delete", "Không xoá được.") }
    static func failUpload(_ name: String) -> String { f("fail.upload", "Không gửi được %@.", name) }
    static func failDownload(_ name: String) -> String { f("fail.download", "Không tải được %@ về Mac.", name) }
    static var failGeneric: String { t("fail.generic", "Không làm được việc này.") }

    // MARK: APK install

    static var installTitle: String { t("install.title", "Đang cài lên máy") }
    static var installConnecting: String { t("install.connecting", "Đang kết nối gỡ lỗi USB…") }
    static var installApprove: String {
        t("install.approve", "Mở khoá điện thoại và bấm Cho phép ở hộp thoại Gỡ lỗi USB (nên tích Luôn cho phép).")
    }
    static var installInstalling: String { t("install.installing", "Đang cài… Nếu điện thoại hỏi thì bấm Cài đặt.") }
    static var installDoneTitle: String { t("install.done.title", "Đã cài xong") }
    static func installDoneOne(_ name: String) -> String { f("install.done.one", "Đã cài %@ lên máy.", name) }
    static func installDoneMany(_ count: Int) -> String {
        f("install.done.other", "Đã cài %@ app lên máy.", String(count))
    }
    static var installCancelled: String { t("install.cancelled", "Đã huỷ cài đặt.") }
    static func installRestricted(_ name: String) -> String {
        f("install.restricted", "Điện thoại chặn cài %@ qua USB. Máy Xiaomi thì vào Tuỳ chọn nhà phát triển, bật Cài đặt qua USB; khi điện thoại hỏi thì bấm Cài đặt.", name)
    }
    static func installDowngrade(_ name: String) -> String {
        f("install.downgrade", "Không cài được %@ vì trên máy đang có bản mới hơn. Gỡ bản trên máy rồi cài lại.", name)
    }
    static func installSignature(_ name: String) -> String {
        f("install.signature", "Không cài được %@ vì app cùng tên trên máy do nhà phát triển khác ký. Gỡ app cũ trên máy trước (dữ liệu của app đó sẽ mất).", name)
    }
    static func installNoSpace(_ name: String) -> String {
        f("install.noSpace", "Điện thoại không đủ chỗ để cài %@. Xoá bớt app hoặc file trên máy rồi thử lại.", name)
    }
    static func installOlderAndroid(_ name: String) -> String {
        f("install.olderAndroid", "%@ cần bản Android mới hơn bản đang chạy trên điện thoại này.", name)
    }
    static func installWrongCPU(_ name: String) -> String {
        f("install.wrongCPU", "%@ không chạy được trên chip của điện thoại này. Tìm bản APK khác, thường ghi arm64-v8a.", name)
    }
    static func installBadFile(_ name: String) -> String {
        f("install.badFile", "File %@ bị hỏng hoặc không phải APK hợp lệ. Tải lại file rồi thử.", name)
    }
    static func installGeneric(_ name: String) -> String {
        f("install.generic", "Không cài được %@. Thử lại; nếu vẫn lỗi thì chép file sang máy và mở trên điện thoại để xem lý do.", name)
    }
    static var adbNotFound: String {
        t("adb.notFound", "Chưa bật Gỡ lỗi USB trên điện thoại nên chưa cài APK được. Vào Cài đặt > Tuỳ chọn nhà phát triển, bật Gỡ lỗi USB (máy Xiaomi bật thêm Cài đặt qua USB), rồi kéo file APK vào lại.")
    }
    static var adbInUse: String {
        t("adb.inUse", "Một chương trình khác (adb, Android Studio hoặc scrcpy) đang giữ kết nối gỡ lỗi với điện thoại. Tắt chương trình đó, hoặc chạy adb kill-server trong Terminal, rồi kéo file APK vào lại.")
    }
    static var adbNotAllowed: String {
        t("adb.notAllowed", "Điện thoại chưa cho phép Mac này. Mở khoá máy, kéo file APK vào lại và bấm Cho phép ở hộp thoại Gỡ lỗi USB.")
    }
    static var adbUnsupported: String {
        t("adb.unsupported", "Điện thoại này chạy Android quá cũ (trước Android 7) nên app không tự cài được. Kéo file APK vào tab bộ nhớ để chép sang máy, rồi mở trên điện thoại để cài.")
    }
    static var adbKeyUnavailable: String {
        t("adb.keyUnavailable", "Không tạo được khoá kết nối cho app. Kiểm tra Mac còn chỗ trống rồi thử lại.")
    }
    static var adbDisconnected: String {
        t("adb.disconnected", "Mất kết nối gỡ lỗi với điện thoại giữa chừng. Kiểm tra cáp rồi kéo file APK vào lại.")
    }
    static func installAlsoDone(_ names: String) -> String { f("install.alsoDone", "Đã cài xong trước đó: %@.", names) }
    static var installTab: String { t("install.tab", "Cài APK") }
    static var installTabHelp: String { t("help.installTab", "Kéo file APK vào tab này để cài thẳng lên điện thoại") }
    static var installDropTitle: String { t("install.drop.title", "Kéo file APK vào đây để cài") }
    static var installDropMessage: String {
        t("install.drop.message", "App cài thẳng lên điện thoại, không để lại file trên máy, file trên Mac giữ nguyên. Cần bật Gỡ lỗi USB trong Tuỳ chọn nhà phát triển (máy Xiaomi bật thêm Cài đặt qua USB). Muốn chỉ chép file APK thì kéo vào tab bộ nhớ.")
    }
    static var installPick: String { t("install.pick", "Chọn file APK…") }
    static var installPickPrompt: String { t("panel.install.prompt", "Cài lên máy") }
    static var installDropHere: String { t("install.dropHere", "Thả để cài lên máy") }
    static var installOnlyAPK: String {
        t("install.onlyAPK", "Tab này chỉ nhận file .apk. Muốn chép file khác thì kéo vào tab bộ nhớ.")
    }
}
