#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="StopTahoeUpdates.app"
BIN="StopTahoeUpdates"

echo "Building $APP ..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library \
    -framework SwiftUI -framework AppKit \
    Sources/StopTahoe/main.swift \
    -o "$APP/Contents/MacOS/$BIN"

cp Info.plist "$APP/Contents/Info.plist"

# Ad-hoc sign so Gatekeeper / TCC treat it as a stable identity.
codesign --force --deep --sign - "$APP" 2>/dev/null || true

echo "Done: $(pwd)/$APP"
echo "Run it with:  open $APP"
