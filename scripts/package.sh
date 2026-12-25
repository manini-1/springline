#!/bin/bash
# Builds Headroom.app: the window, the server beside it and the icon.
#
#     package.sh [FOLDER]     build/ by default. Use another one while the app in build/ is open.
set -euo pipefail
cd "$(dirname "$0")/.."
app=${1:-build}/Headroom.app
tmp=${1:-build}/parts
if pgrep -f "^$(cd "$(dirname "$app")" 2>/dev/null && pwd -P)/Headroom.app/" >/dev/null; then
    echo "$app is running. Quit it first, or name another folder."; exit 1
fi
mkdir -p "$tmp"

# One after the other: a second build in the same folder cancels the first.
blood build headroom.app.main -o "$tmp/headroom-app" --release
blood build headroom.server.main -o "$tmp/headroom" --release
clang -fobjc-arc app/mac/icon.m -framework AppKit -o "$tmp/icon"
"$tmp/icon" "$tmp/Headroom.iconset"
iconutil -c icns "$tmp/Headroom.iconset" -o "$tmp/Headroom.icns"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$tmp/headroom-app" "$tmp/headroom" "$app/Contents/MacOS/"
cp "$tmp/Headroom.icns" "$app/Contents/Resources/"
# MallocSpaceEfficient=1 lets macOS take freed memory back at once. Otherwise it stays with the app, and at rest that
# is about half of what the app holds. Apple doesn't document this. Should a later macOS ignore it, the app is only as
# large as before, and "without its window" in scripts/check-window.py fails. malloc_zone_pressure_relief, the
# documented way, gives nothing back on macOS 27. macOS sets it whenever it opens the app: from Finder, `open` or at
# login. The server gets it in app/server_process.blood.
# LSUIElement keeps macOS from showing the app in the Dock before the app has read whether it is to start with only the
# menu bar icon. With a window it puts itself in the Dock.
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Headroom</string>
<key>CFBundleDisplayName</key><string>Headroom</string>
<key>CFBundleIdentifier</key><string>local.headroom</string>
<key>CFBundleExecutable</key><string>headroom-app</string>
<key>CFBundleIconFile</key><string>Headroom</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSEnvironment</key><dict><key>MallocSpaceEfficient</key><string>1</string></dict>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
<key>NSHumanReadableCopyright</key><string>Everything stays on this Mac.</string>
</dict></plist>
P
codesign --force --sign - "$app/Contents/MacOS/headroom"
codesign --force --sign - "$app"
echo "$app"
