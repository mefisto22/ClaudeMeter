#!/bin/bash
# Builds ClaudeMeter (Release) signed with a local self-signed identity and installs it
# to /Applications, replacing the running copy. The previous app is zipped first.
#
# A stable signing identity keeps macOS Keychain "Always Allow" decisions valid across
# rebuilds; ad-hoc signing would ask for the login password after every build.
#
# Usage: scripts/install-local.sh [--no-launch]

set -euo pipefail

IDENTITY="${CLAUDEMETER_SIGNING_IDENTITY:-ClaudeMeter Local Signing}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${TMPDIR:-/tmp}/claudemeter-build"
APP_NAME="ClaudeMeter.app"
INSTALL_PATH="/Applications/$APP_NAME"
BACKUP_DIR="$HOME/Library/Application Support/ClaudeMeter-backups"
LAUNCH=1
[[ "${1:-}" == "--no-launch" ]] && LAUNCH=0

if ! security find-identity -v -p codesigning | grep -q "\"$IDENTITY\""; then
    echo "Signing identity \"$IDENTITY\" not found (see handoff.md, section 6)." >&2
    exit 1
fi

echo "==> Building Release signed with \"$IDENTITY\"..."
xcodebuild build \
    -project "$PROJECT_DIR/ClaudeMeter.xcodeproj" \
    -scheme ClaudeMeter \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGN_IDENTITY="$IDENTITY" \
    CODE_SIGN_STYLE=Manual \
    DEVELOPMENT_TEAM= \
    OTHER_CODE_SIGN_FLAGS="--timestamp=none" \
    -quiet

BUILT_APP="$BUILD_DIR/Build/Products/Release/$APP_NAME"
codesign --verify --deep --strict "$BUILT_APP"

if pgrep -x ClaudeMeter >/dev/null; then
    echo "==> Quitting running ClaudeMeter..."
    osascript -e 'tell application id "com.eddmann.ClaudeMeter" to quit' >/dev/null 2>&1 || true
    for _ in {1..20}; do
        pgrep -x ClaudeMeter >/dev/null || break
        sleep 0.25
    done
    pkill -x ClaudeMeter 2>/dev/null || true
fi

if [[ -d "$INSTALL_PATH" ]]; then
    mkdir -p "$BACKUP_DIR"
    BACKUP="$BACKUP_DIR/ClaudeMeter-$(date +%Y%m%d-%H%M%S).zip"
    echo "==> Backing up current app to $BACKUP"
    ditto -c -k --keepParent "$INSTALL_PATH" "$BACKUP"
    rm -rf "$INSTALL_PATH"
fi

echo "==> Installing to $INSTALL_PATH"
ditto "$BUILT_APP" "$INSTALL_PATH"

if [[ $LAUNCH -eq 1 ]]; then
    open "$INSTALL_PATH"
    echo "==> Launched. On first launch after replacing the original app, macOS asks once"
    echo "    for access to the old session key: choose \"Always Allow\"."
fi
