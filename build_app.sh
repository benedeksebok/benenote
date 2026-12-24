#!/bin/zsh
# Builds "dist/BeneNote++.app". Usage: ./build_app.sh [--dmg] [--install]
#   --dmg       also makes the disk image dist/BeneNote++.dmg
#   --install   also copies the app to /Applications
set -euo pipefail
cd "$(dirname "$0")"
NAME="BeneNote++"
APP="dist/$NAME.app"
mkdir -p build dist

if [ ! -f build/AppIcon.icns ] || [ packaging/make_icon.swift -nt build/AppIcon.icns ]; then
  echo "› Making icon…"
  swiftc packaging/make_icon.swift -o build/make_icon
  build/make_icon build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

echo "› Compiling…"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx13.0" Sources/*.swift -o "build/$NAME"

echo "› Assembling app…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "build/$NAME" "$APP/Contents/MacOS/"
cp build/AppIcon.icns "$APP/Contents/Resources/"
cp packaging/Info.plist "$APP/Contents/"

# A stable signing identity keeps the folder permissions granted in macOS after a rebuild; without one, sign ad hoc.
SIGN_ID="${CODESIGN_IDENTITY:-BeneView Local Signing}"
security find-identity -p codesigning | grep -qF "$SIGN_ID" || SIGN_ID="-"
codesign --force --sign "$SIGN_ID" "$APP"
echo "✓ Done: $(pwd)/$APP"

if [[ " $* " == *" --dmg "* ]]; then
  echo "› Creating disk image…"
  packaging/make_dmg.sh "$APP" "dist/$NAME.dmg" "$NAME" "Tabbed text editor for macOS"
  echo "✓ Done: $(pwd)/dist/$NAME.dmg"
fi

if [[ " $* " == *" --install "* ]]; then
  osascript -e "quit app \"$NAME\"" 2>/dev/null || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  echo "✓ Installed: /Applications/$NAME.app"
fi
