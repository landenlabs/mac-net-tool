#!/bin/bash
# Copyright (c) 2026 LanDen Labs - Dennis Lang
#
# Builds a release binary and packages it as a proper .app bundle, then
# installs it to /Applications (override with INSTALL_DIR=...).
# A real .app bundle is required: macOS only lets a bundled app with an
# NSLocationUsageDescription ask for Location access, and without that
# permission CoreWLAN hides every SSID and BSSID.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MacNetTool"
VERSION=$(cat VERSION 2>/dev/null || echo "1.0.0")
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"

echo "Building $APP_NAME $VERSION release binary..."
swift build -c release
BIN_DIR=$(swift build -c release --show-bin-path)

pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
sed "s/__VERSION__/$VERSION/g" Packaging/Info.plist > "$APP_BUNDLE/Contents/Info.plist"

codesign --force --deep --sign - "$APP_BUNDLE"

echo "Installed $APP_BUNDLE"
if [ "${NO_LAUNCH:-0}" != "1" ]; then
    open "$APP_BUNDLE"
fi
