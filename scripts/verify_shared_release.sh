#!/usr/bin/env bash
# Verify the identity and update metadata of the shared production build.
set -euo pipefail

APP="$1"
test -d "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

SIGNING_INFO="$(codesign -dvvv "$APP" 2>&1)"
if ! grep -Fq "Authority=Developer ID Application:" <<<"$SIGNING_INFO"; then
  echo "Expected a Developer ID Application signature." >&2
  echo "$SIGNING_INFO" >&2
  exit 1
fi

ENTITLEMENTS="$(codesign -d --entitlements :- "$APP" 2>/dev/null)"
if GET_TASK_ALLOW="$(printf '%s' "$ENTITLEMENTS" | plutil -extract com.apple.security.get-task-allow raw -o - - 2>/dev/null)"; then
  if [ "$GET_TASK_ALLOW" = "true" ]; then
    echo "Distribution app contains the development-only get-task-allow entitlement." >&2
    exit 1
  fi
fi

INFO_PLIST="$APP/Contents/Info.plist"
echo "version=$(plutil -extract CFBundleShortVersionString raw -o - "$INFO_PLIST")"
echo "build=$(plutil -extract CFBundleVersion raw -o - "$INFO_PLIST")"
echo "feed=$(plutil -extract SUFeedURL raw -o - "$INFO_PLIST")"
test -n "$(plutil -extract SUPublicEDKey raw -o - "$INFO_PLIST")"
test -f "$APP/Contents/Frameworks/Sparkle.framework/Sparkle"
echo "Shared release OK: Developer ID signed with Sparkle configured."
