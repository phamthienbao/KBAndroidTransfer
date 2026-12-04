# Settings shared by make-app.sh and release.sh. Override any of them from the environment.
APP_NAME="KBAndroidTransfer"
# Change to your own reverse-domain ID before the first public release; it must never change after.
BUNDLE_ID="${BUNDLE_ID:-com.kb.KBAndroidTransfer}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
MIN_MACOS="14.0"
# "-" signs ad hoc (runs on this Mac only). For sharing, use your
# "Developer ID Application: Name (TEAMID)" identity from `security find-identity -v -p codesigning`.
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
# Keychain profile created with `xcrun notarytool store-credentials`.
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
