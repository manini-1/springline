#!/bin/bash
# Compiles app/icon/Springline.icon, which Icon Composer opens, into the two files that the app carries.
# Only needed after a change to it. They are in the repository because actool comes with Xcode, not with
# its command line tools.
#
#     Assets.car      the icon in light, dark, clear and tinted, for macOS to choose from
#     Springline.icns   one look for whatever doesn't read Assets.car
#
# Every shape has to be an outline that is filled. A line with a width looks right in Assets.car, but in the pictures
# for older systems and in Springline.icns actool fills what it goes round. So look at Springline.icns too.
set -euo pipefail
cd "$(dirname "$0")/../app/icon"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
xcrun actool Springline.icon --compile "$out" --platform macosx --minimum-deployment-target 15.0 \
    --app-icon Springline --output-partial-info-plist "$out/Info.plist" --output-format human-readable-text
mv "$out/Assets.car" "$out/Springline.icns" .
ls -l Assets.car Springline.icns
