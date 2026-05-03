#!/usr/bin/env bash
set -euo pipefail

APP_NAME="InputSourceMarker"
PRODUCT_NAME="InputSourceMarker"
BUNDLE_ID="com.ursoftware.inputsourcemarker"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_CONFIG="debug"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
SYSTEM_APP_PATH="/Applications/$APP_NAME.app"
EXECUTABLE="$ROOT_DIR/.build/$BUILD_CONFIG/$PRODUCT_NAME"

usage() {
  cat <<'EOF'
Usage: script/build_and_run.sh [--verify] [--logs]

Builds InputSourceMarker, stages a local .app bundle, copies it to /Applications, and launches it.
EOF
}

VERIFY=0
LOGS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --verify)
      VERIFY=1
      ;;
    --logs)
      LOGS=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

cd "$ROOT_DIR"

if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  pkill -x "$APP_NAME" || true
  sleep 0.3
fi

swift build

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE"

echo "Installing to /Applications..."
rm -rf "$SYSTEM_APP_PATH"
cp -R "$APP_BUNDLE" "$SYSTEM_APP_PATH"

echo "Launching from $SYSTEM_APP_PATH..."
/usr/bin/open -n "$SYSTEM_APP_PATH"

if [[ "$VERIFY" -eq 1 ]]; then
  for _ in {1..20}; do
    if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
      echo "$APP_NAME is running"
      break
    fi
    sleep 0.2
  done
  pgrep -x "$APP_NAME" >/dev/null
  sleep 1
  pgrep -x "$APP_NAME" >/dev/null
fi

if [[ "$LOGS" -eq 1 ]]; then
  /usr/bin/log stream --style compact --info --predicate "process == '$APP_NAME'"
fi
