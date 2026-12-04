#!/bin/zsh
# Builds build/KBAndroidTransfer.app: release binary, bundled libmtp/libusb, icon,
# translations and licences, signed inside-out with SIGN_IDENTITY (see config.sh).
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/config.sh

command -v pkg-config >/dev/null || { echo "Cần pkg-config: brew install pkg-config" >&2; exit 1; }
./scripts/check-strings.sh
# Rebuilds only when versions or the minimum macOS changed (see the stamp in build-deps.sh).
./scripts/build-deps.sh
[[ -f Resources/AppIcon.icns ]] || swift scripts/make-icon.swift Resources/AppIcon-source.webp

DEPS_LIB="$PWD/build/deps/prefix/lib"
# Point SwiftPM's pkg-config lookup at our own build, never at Homebrew's.
export PKG_CONFIG_PATH="$DEPS_LIB/pkgconfig"
export PKG_CONFIG_LIBDIR="$DEPS_LIB/pkgconfig"
SCRATCH="build/swift"
swift build -c release --arch arm64 --scratch-path "$SCRATCH" \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks
BIN="$(swift build -c release --arch arm64 --scratch-path "$SCRATCH" --show-bin-path)/$APP_NAME"

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources/Licenses"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
# SwiftPM adds rpaths into the local toolchain (Xcode, Xcode-beta, Command Line Tools);
# users don't have those and the app needs nothing there. Keep only the allowed ones.
ALLOWED_RPATHS=("@executable_path/../Frameworks" "/usr/lib/swift")
rpaths() {
    otool -l "$1" | awk '/cmd LC_RPATH/{getline; getline; print}' | sed -E 's/^ *path //; s/ \(offset [0-9]+\)$//'
}
# Read the list first: the binary is rewritten inside the loop.
for rpath in "${(@f)$(rpaths "$APP/Contents/MacOS/$APP_NAME")}"; do
    if (( ! ${ALLOWED_RPATHS[(Ie)$rpath]} )); then
        install_name_tool -delete_rpath "$rpath" "$APP/Contents/MacOS/$APP_NAME"
    fi
done
cp "$DEPS_LIB/libmtp.9.dylib" "$DEPS_LIB/libusb-1.0.0.dylib" "$APP/Contents/Frameworks/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/en.lproj Resources/vi.lproj "$APP/Contents/Resources/"
cp build/deps/licenses/* "$APP/Contents/Resources/Licenses/"
sed -e "s/__APP_NAME__/$APP_NAME/g" -e "s/__BUNDLE_ID__/$BUNDLE_ID/g" \
    -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD_NUMBER__/$BUILD_NUMBER/g" \
    -e "s/__MIN_MACOS__/$MIN_MACOS/g" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint -s "$APP/Contents/Info.plist"

# The app must not depend on anything outside itself and the system.
if otool -L "$APP/Contents/MacOS/$APP_NAME" "$APP"/Contents/Frameworks/*.dylib | grep -F -e /opt/homebrew -e /usr/local -e "$PWD"; then
    echo "App vẫn trỏ ra thư viện ngoài app (xem dòng ở trên). Dừng lại." >&2
    exit 1
fi
for bin in "$APP/Contents/MacOS/$APP_NAME" "$APP"/Contents/Frameworks/*.dylib; do
    for rpath in "${(@f)$(rpaths "$bin")}"; do
        if [[ -n "$rpath" ]] && (( ! ${ALLOWED_RPATHS[(Ie)$rpath]} )); then
            echo "Còn rpath ngoài app trong ${bin##*/}: $rpath. Dừng lại." >&2
            exit 1
        fi
    done
done

# Sign inside-out: libraries first, then the app. Hardened runtime and a secure
# timestamp only with a real identity; notarization requires both.
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    SIGN_FLAGS=(--force --sign -)
else
    SIGN_FLAGS=(--force --sign "$SIGN_IDENTITY" --options runtime --timestamp)
fi
for lib in "$APP"/Contents/Frameworks/*.dylib; do
    codesign "${SIGN_FLAGS[@]}" "$lib"
done
codesign "${SIGN_FLAGS[@]}" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
# Notarization rejects code without hardened runtime or a secure timestamp; catch it here.
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    for code in "$APP" "$APP"/Contents/Frameworks/*.dylib; do
        details="$(codesign -dvv "$code" 2>&1)"
        if [[ "$details" != *"(runtime)"* || "$details" != *"Timestamp="* ]]; then
            echo "${code##*/} thiếu hardened runtime hoặc dấu thời gian. Dừng lại." >&2
            exit 1
        fi
    done
fi

echo "Xong: $PWD/$APP (ký bằng: $SIGN_IDENTITY)"
