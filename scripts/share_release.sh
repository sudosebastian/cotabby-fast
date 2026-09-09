#!/usr/bin/env bash
# Install a verified Developer ID export at the stable shared-build path and create Sparkle-ready ZIPs.
set -euo pipefail

APP_NAME="$1"
BUILDS_DIR="$2"
PRODUCT="$3"

if [ ! -d "$PRODUCT" ]; then
  echo "Exported app not found: $PRODUCT" >&2
  exit 1
fi

case "$APP_NAME" in
  ""|*/*) echo "Invalid app name: $APP_NAME" >&2; exit 1 ;;
esac
case "$BUILDS_DIR" in
  ""|/) echo "Unsafe builds directory: $BUILDS_DIR" >&2; exit 1 ;;
esac

SIGNING_INFO="$(codesign -dvvv "$PRODUCT" 2>&1)"
if ! grep -Fq "Authority=Developer ID Application:" <<<"$SIGNING_INFO"; then
  echo "Refusing to share an app that is not Developer ID signed." >&2
  echo "$SIGNING_INFO" >&2
  exit 1
fi
codesign --verify --deep --strict --verbose=2 "$PRODUCT"

VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$PRODUCT/Contents/Info.plist")"
ZIP_NAME="$APP_NAME-$VERSION.zip"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/tabfast-share.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
STAGED_APP="$STAGING/$APP_NAME.app"

# Strip filesystem metadata before packaging, then re-check the signature. Extended attributes are
# not part of the signature, but AppleDouble files can pollute a ZIP copied through network shares.
ditto --noextattr --noacl --norsrc "$PRODUCT" "$STAGED_APP"
/usr/bin/xattr -cr "$STAGED_APP" || true
find "$STAGED_APP" \( -name '._*' -o -name '.DS_Store' \) -delete 2>/dev/null || true
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"

mkdir -p "$BUILDS_DIR"
INSTALL_STAGING="$(mktemp -d "$BUILDS_DIR/.tabfast-release.XXXXXX")"
INSTALL_APP="$INSTALL_STAGING/$APP_NAME.app"
PREVIOUS_APP="$INSTALL_STAGING/previous.app"
ditto "$STAGED_APP" "$INSTALL_APP"

if [ -d "$BUILDS_DIR/$APP_NAME.app" ]; then
  mv "$BUILDS_DIR/$APP_NAME.app" "$PREVIOUS_APP"
fi
if ! mv "$INSTALL_APP" "$BUILDS_DIR/$APP_NAME.app"; then
  if [ -d "$PREVIOUS_APP" ]; then
    mv "$PREVIOUS_APP" "$BUILDS_DIR/$APP_NAME.app"
  fi
  echo "Could not install the shared app at $BUILDS_DIR/$APP_NAME.app" >&2
  exit 1
fi
rm -rf "$INSTALL_STAGING"
/usr/bin/xattr -cr "$BUILDS_DIR/$APP_NAME.app" || true

rm -f "$BUILDS_DIR/$ZIP_NAME" "$BUILDS_DIR/$APP_NAME.zip"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --noacl --keepParent \
  "$STAGED_APP" "$BUILDS_DIR/$ZIP_NAME"
cp "$BUILDS_DIR/$ZIP_NAME" "$BUILDS_DIR/$APP_NAME.zip"
/usr/bin/xattr -cr "$BUILDS_DIR/$ZIP_NAME" "$BUILDS_DIR/$APP_NAME.zip" || true

if unzip -Z1 "$BUILDS_DIR/$ZIP_NAME" | grep -Eq '(^|/)\._|(^|/)\.DS_Store$|^__MACOSX/'; then
  echo "Packaged ZIP contains unwanted Finder metadata." >&2
  exit 1
fi
unzip -t "$BUILDS_DIR/$ZIP_NAME" >/dev/null

VERIFY_DIR="$STAGING/verify"
ditto -x -k "$BUILDS_DIR/$ZIP_NAME" "$VERIFY_DIR"
codesign --verify --deep --strict "$VERIFY_DIR/$APP_NAME.app"

echo "Shared release: $BUILDS_DIR/$APP_NAME.app"
echo "Sparkle ZIP:    $BUILDS_DIR/$ZIP_NAME"
