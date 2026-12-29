#!/bin/bash
# Builds Springline.app: the window, the server beside it and the icon.
#
#     package.sh [FOLDER]     build/ by default. Use another one while the app in build/ is open.
set -euo pipefail
cd "$(dirname "$0")/.."
app=${1:-build}/Springline.app
tmp=${1:-build}/parts
if pgrep -f "^$(cd "$(dirname "$app")" 2>/dev/null && pwd -P)/Springline.app/" >/dev/null; then
    echo "$app is running. Quit it first, or name another folder."; exit 1
fi
mkdir -p "$tmp"

# One after the other: a second build in the same folder cancels the first.
blood build springline.launch.main -o "$tmp/springline-app" --release
blood build springline.server.main -o "$tmp/springline" --release

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$tmp/springline-app" "$tmp/springline" "$app/Contents/MacOS/"
# See scripts/icon.sh.
cp app/icon/Assets.car app/icon/Springline.icns "$app/Contents/Resources/"
# About has a link to it. As plain text, so that every Mac has an app for it.
{ cat LICENSE; printf '\n\n'; cat THIRD-PARTY-NOTICES.md; } > "$app/Contents/Resources/Licenses.txt"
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
<key>CFBundleName</key><string>Springline</string>
<key>CFBundleDisplayName</key><string>Springline</string>
<key>CFBundleIdentifier</key><string>fun.springline.app</string>
<key>CFBundleExecutable</key><string>springline-app</string>
<key>CFBundleIconFile</key><string>Springline</string>
<key>CFBundleIconName</key><string>Springline</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSEnvironment</key><dict><key>MallocSpaceEfficient</key><string>1</string></dict>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Mosab Anini</string>
</dict></plist>
P
codesign --force --sign - "$app/Contents/MacOS/springline"
codesign --force --sign - "$app"
echo "$app"
