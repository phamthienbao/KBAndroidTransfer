#!/bin/zsh
# Builds libusb and libmtp from their official source releases for macOS 14+ (arm64)
# into build/deps, as @rpath dylibs ready to ship inside the app.
# Homebrew's bottles target the running macOS, so they cannot be shipped to older systems.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/config.sh
ROOT="$PWD"
DEPS="$ROOT/build/deps"
ARCH="arm64"

# EXTERNAL: same URLs and SHA-256 as Homebrew's libusb and libmtp formulae.
LIBUSB_VERSION="1.0.30"
LIBUSB_URL="https://github.com/libusb/libusb/releases/download/v$LIBUSB_VERSION/libusb-$LIBUSB_VERSION.tar.bz2"
LIBUSB_SHA256="fea36f34f9156400209595e300840767ab1a385ede1dc7ee893015aea9c6dbaf"
LIBMTP_VERSION="1.1.23"
LIBMTP_URL="https://downloads.sourceforge.net/project/libmtp/libmtp/$LIBMTP_VERSION/libmtp-$LIBMTP_VERSION.tar.gz"
LIBMTP_SHA256="74a2b6e8cb4a0304e95b995496ea3ac644c29371649b892b856e22f12a0bdeed"

command -v pkg-config >/dev/null || { echo "Cần pkg-config để build libmtp: brew install pkg-config" >&2; exit 1; }

# Written as the very last step, so a half-finished run or a changed version or
# minimum macOS always triggers a rebuild.
STAMP_WANTED="libusb $LIBUSB_VERSION $LIBUSB_SHA256 | libmtp $LIBMTP_VERSION $LIBMTP_SHA256 | macOS $MIN_MACOS $ARCH"
if [[ "${1:-}" != "--force" && -f "$DEPS/.stamp" && "$(cat "$DEPS/.stamp")" == "$STAMP_WANTED" \
      && -f "$DEPS/prefix/lib/libmtp.9.dylib" && -f "$DEPS/prefix/lib/libusb-1.0.0.dylib" ]]; then
    # The .pc files hold an absolute path; if the project folder moved, point them here.
    sed -i '' "s|^prefix=.*|prefix=$DEPS/prefix|" "$DEPS"/prefix/lib/pkgconfig/*.pc
    echo "Thư viện trong build/deps đã đúng phiên bản. Chạy lại với --force để build lại."
    exit 0
fi

# Build into a fresh folder and swap it in only on success, so a failed or offline
# run never destroys a working build/deps.
WORK="$ROOT/build/deps.new"
rm -rf "$WORK"
SRC="$WORK/src"
PREFIX="$WORK/prefix"
mkdir -p "$SRC" "$PREFIX"

fetch() {
    local url="$1" sha="$2" file="$SRC/${1##*/}"
    curl -fL --retry 3 -o "$file" "$url"
    local actual
    actual="$(shasum -a 256 "$file" | cut -d' ' -f1)"
    if [[ "$actual" != "$sha" ]]; then
        echo "Sai mã kiểm tra cho ${file##*/}: mong $sha, nhận $actual. Dừng lại." >&2
        exit 1
    fi
    tar -xf "$file" -C "$SRC"
}

# Any API newer than MIN_MACOS is an error, not a warning: it would crash on older systems.
export CFLAGS="-arch $ARCH -mmacosx-version-min=$MIN_MACOS -O2 -Werror=unguarded-availability-new"
export LDFLAGS="-arch $ARCH -mmacosx-version-min=$MIN_MACOS"
export MACOSX_DEPLOYMENT_TARGET="$MIN_MACOS"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
JOBS="$(sysctl -n hw.ncpu)"

fetch "$LIBUSB_URL" "$LIBUSB_SHA256"
(
    cd "$SRC/libusb-$LIBUSB_VERSION"
    # WORKAROUND: the SDK has pipe2, but only macOS 27+ does; libusb falls back to pipe + fcntl.
    ac_cv_func_pipe2=no ./configure --prefix="$PREFIX" --disable-static --host=aarch64-apple-darwin
    make -j"$JOBS"
    make install
)

fetch "$LIBMTP_URL" "$LIBMTP_SHA256"
(
    cd "$SRC/libmtp-$LIBMTP_VERSION"
    # mtpz needs libgcrypt and only matters for old Zune players.
    ./configure --prefix="$PREFIX" --disable-static --disable-mtpz --host=aarch64-apple-darwin
    make -j"$JOBS"
    make install
)

# Rewrite install names so the libraries load from the app's Frameworks folder.
LIB="$PREFIX/lib"
install_name_tool -id "@rpath/libusb-1.0.0.dylib" "$LIB/libusb-1.0.0.dylib"
install_name_tool -id "@rpath/libmtp.9.dylib" "$LIB/libmtp.9.dylib"
install_name_tool -change "$LIB/libusb-1.0.0.dylib" "@rpath/libusb-1.0.0.dylib" "$LIB/libmtp.9.dylib"

# LGPL: ship each library's licence with the app.
mkdir -p "$WORK/licenses"
cp "$SRC/libusb-$LIBUSB_VERSION/COPYING" "$WORK/licenses/libusb-COPYING.txt"
cp "$SRC/libmtp-$LIBMTP_VERSION/COPYING" "$WORK/licenses/libmtp-COPYING.txt"
cat > "$WORK/licenses/SOURCES.txt" <<EOT
KBAndroidTransfer uses these libraries, unmodified, under the GNU LGPL 2.1 or later.
They are linked dynamically from Contents/Frameworks. To use a modified build,
replace the dylib there and re-sign the app (macOS refuses unsigned or differently
signed libraries in a signed app). Source code: the URLs below, or ask the publisher
for a copy of the exact tarballs.

libusb $LIBUSB_VERSION - $LIBUSB_URL
libmtp $LIBMTP_VERSION - $LIBMTP_URL
EOT

# libtool archives are not used by anything here and would keep the temp folder's path.
rm -f "$PREFIX"/lib/*.la
rm -rf "$DEPS"
mv "$WORK" "$DEPS"
# The .pc files record the folder they were built in; point them at the final one.
sed -i '' "s|$WORK|$DEPS|g" "$DEPS"/prefix/lib/pkgconfig/*.pc
echo "$STAMP_WANTED" > "$DEPS/.stamp"
echo "Xong: thư viện nằm ở $DEPS/prefix/lib"
otool -L "$DEPS/prefix/lib/libmtp.9.dylib"
