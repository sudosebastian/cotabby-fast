#!/usr/bin/env bash
# Build, stage, and launch the stable, signed development app.
#
# This is the command-line counterpart to running the Cotabby Dev scheme in Xcode. It deliberately
# shares the repo-local DerivedData directory used by validation commands so package downloads and
# module caches are reused. Because SwiftPM records binary-artifact paths absolutely, the preflight
# below sets that generated state aside when a checkout moves to a different volume or worktree.
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Tabfast Dev"
SCHEME_NAME="Cotabby Dev"
BUNDLE_ID="com.jacobfu.tabfast.dev"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA="$ROOT_DIR/build/DerivedData"
BUILT_APP_BUNDLE="$DERIVED_DATA/Build/Products/Debug/$APP_NAME.app"
BUILDS_DIR="/Volumes/site06-vault/builds/Tabfast"
APP_BUNDLE="$BUILDS_DIR/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

repair_relocated_derived_data() {
  local package_state="$DERIVED_DATA/SourcePackages/workspace-state.json"
  local artifact_path stale_artifact recovery_root

  [ -f "$package_state" ] || return 0

  stale_artifact=""
  while IFS= read -r artifact_path; do
    case "$artifact_path" in
      "$DERIVED_DATA"/*)
        ;;
      */build/DerivedData/SourcePackages/artifacts/*)
        stale_artifact="$artifact_path"
        break
        ;;
    esac
  done < <(sed -n 's/^[[:space:]]*"path" : "\(.*\)",$/\1/p' "$package_state")

  [ -n "$stale_artifact" ] || return 0

  recovery_root="$(mktemp -d "${TMPDIR:-/tmp}/cotabby-derived-data.XXXXXX")"
  echo "DerivedData belongs to a relocated checkout:"
  echo "  $stale_artifact"
  echo "Rebuilding package state for:"
  echo "  $DERIVED_DATA"
  mv "$DERIVED_DATA" "$recovery_root/DerivedData"
  echo "Moved the stale generated cache to:"
  echo "  $recovery_root/DerivedData"
}

repair_relocated_derived_data

stage_shared_app() {
  local staging_root staged_app previous_app

  mkdir -p "$BUILDS_DIR"
  staging_root="$(mktemp -d "$BUILDS_DIR/.tabfast-dev.XXXXXX")"
  staged_app="$staging_root/$APP_NAME.app"
  previous_app="$staging_root/previous.app"

  # Copy and validate before replacing the stable path. Keeping staging on the same volume makes
  # the final rename atomic, so launch services never sees a half-copied application bundle.
  ditto --noextattr --noacl --norsrc "$BUILT_APP_BUNDLE" "$staged_app"
  /usr/bin/xattr -cr "$staged_app" || true
  codesign --verify --deep --strict --verbose=2 "$staged_app"

  if [ -d "$APP_BUNDLE" ]; then
    mv "$APP_BUNDLE" "$previous_app"
  fi

  if ! mv "$staged_app" "$APP_BUNDLE"; then
    if [ -d "$previous_app" ]; then
      mv "$previous_app" "$APP_BUNDLE"
    fi
    echo "Could not install the new development app at $APP_BUNDLE" >&2
    return 1
  fi

  rm -rf "$staging_root"
  echo "Staged signed development app at:"
  echo "  $APP_BUNDLE"
}

# Tabfast Dev has its own bundle identity so rebuilding it does not disturb the permissions or
# settings of the production app. It must remain Apple Development-signed: Accessibility and Input
# Monitoring grants are tied to that identity. Stop only the dev process before replacing it.
pkill -x "$APP_NAME" >/dev/null 2>&1 || true

xcodebuild \
  -project "$ROOT_DIR/Cotabby.xcodeproj" \
  -scheme "$SCHEME_NAME" \
  -configuration Debug \
  -destination "platform=macOS" \
  -derivedDataPath "$DERIVED_DATA" \
  build

stage_shared_app

open_app() {
  /usr/bin/open -n "$APP_BUNDLE" --args -cotabby-debug
}

wait_for_app() {
  local attempt
  for attempt in {1..20}; do
    if pgrep -x "$APP_NAME" >/dev/null; then
      return 0
    fi
    sleep 0.25
  done

  echo "$APP_NAME did not launch within 5 seconds" >&2
  return 1
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY" -cotabby-debug
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    wait_for_app
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
