#!/bin/zsh
# Builds a signed, notarized DMG for sharing: build/KBAndroidTransfer-<version>.dmg.
# Needs SIGN_IDENTITY="Developer ID Application: …" and, to notarize, NOTARY_PROFILE.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/config.sh

if [[ "$SIGN_IDENTITY" != "Developer ID Application:"* ]]; then
    echo "Cần chứng chỉ Developer ID Application để phát hành. Đặt SIGN_IDENTITY rồi chạy lại, ví dụ:" >&2
    echo "  SIGN_IDENTITY=\"Developer ID Application: Tên (TEAMID)\" NOTARY_PROFILE=kb-notary ./scripts/release.sh" >&2
    exit 1
fi

if [[ -z "$NOTARY_PROFILE" ]]; then
    echo "Chưa có NOTARY_PROFILE, máy khác mở DMG sẽ bị Gatekeeper chặn." >&2
    echo "Tạo profile một lần: xcrun notarytool store-credentials kb-notary --apple-id <email> --team-id <TEAMID>" >&2
    echo "Rồi chạy lại với NOTARY_PROFILE=kb-notary." >&2
    exit 1
fi

./scripts/make-app.sh

STAGE="build/dmg"
DMG="build/$APP_NAME-$VERSION.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "build/$APP_NAME.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"

# Keep going on a non-zero exit so a rejection still prints Apple's reasons below.
NOTARY_RC=0
RESULT="$(xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)" || NOTARY_RC=$?
print -r -- "$RESULT"
STATUS="$(print -r -- "$RESULT" | plutil -extract status raw -o - - 2>/dev/null || echo "unknown")"
if [[ "$NOTARY_RC" -ne 0 || "$STATUS" != "Accepted" ]]; then
    SUBMISSION="$(print -r -- "$RESULT" | plutil -extract id raw -o - - 2>/dev/null || true)"
    if [[ -z "$SUBMISSION" ]]; then
        echo "Gửi notarize không thành công (mã lỗi $NOTARY_RC). Xem thông báo của notarytool ở trên." >&2
        exit 1
    fi
    echo "Apple không duyệt bản này (trạng thái: $STATUS). Lý do chi tiết:" >&2
    xcrun notarytool log "$SUBMISSION" --keychain-profile "$NOTARY_PROFILE" >&2
    exit 1
fi
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
echo "Xong: $PWD/$DMG đã ký và notarize, gửi cho người dùng Mac chip M được rồi."
