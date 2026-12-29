#!/bin/bash
# Checks the packaged app from inside its own process.
#   scripts/drive.sh open HOME PORT    opens a copy of build/Springline.app, or of $APP, on test data
#   scripts/drive.sh do "COMMAND"...   sends commands (see scripts/drive.m) and prints the answers
# SPRINGLINE_PARTS=FOLDER, build/parts without it, holds what belongs to one opened copy, so that several can be open.
cd "$(dirname "$0")/.."
parts=${SPRINGLINE_PARTS:-build/parts}
id=fun.springline.app.test$(basename "$parts" | sed -n 's/^parts-/./p')
mkdir -p "$parts"
fifo=$parts/drive
if [ "$1" = open ]; then
    # The app that someone uses has this folder and this port. A test must never reach it.
    if [ "$3" = 4777 ] || [ "$(cd "$2" 2>/dev/null && pwd -P)" = "$(cd ~/.springline 2>/dev/null && pwd -P)" ]; then
        echo "use a folder and a port of the test's own"; exit 1
    fi
    # A copy with an id and a name of its own, so that macOS never takes one app for the other.
    copy="$parts/Springline Test.app"
    rm -rf "$copy"; cp -R "${APP:-build/Springline.app}" "$copy" || exit 1
    plutil -replace CFBundleIdentifier -string $id "$copy/Contents/Info.plist"
    plutil -replace CFBundleName -string "Springline Test" "$copy/Contents/Info.plist"
    plutil -replace CFBundleDisplayName -string "Springline Test" "$copy/Contents/Info.plist"
    codesign --force --sign - "$copy" 2>/dev/null || exit 1
    clang -dynamiclib -fobjc-arc -Wno-deprecated-declarations scripts/drive.m -o $parts/drive.dylib \
        -framework AppKit -framework QuartzCore -framework UserNotifications || exit 1
    rm -f $fifo $fifo.out; mkfifo $fifo
    # What macOS sets when it opens the app. Here it is started without macOS's help.
    if saving=$(plutil -extract LSEnvironment.MallocSpaceEfficient raw "$copy/Contents/Info.plist" 2>/dev/null); then
        export MallocSpaceEfficient=$saving
    else
        unset MallocSpaceEfficient
    fi
    # Not through nohup or env: macOS drops the DYLD setting on its way through them.
    trap '' HUP
    SPRINGLINE_HOME=$2 SPRINGLINE_PORT=$3 SPRINGLINE_DRIVE=$PWD/$fifo DYLD_INSERT_LIBRARIES=$PWD/$parts/drive.dylib \
        "$copy/Contents/MacOS/springline-app" -ApplePersistenceIgnoreState YES >$parts/app.log 2>&1 &
    echo $! >$parts/app.pid
    for _ in $(seq 40); do [ -e $fifo.out ] && exit; sleep 0.1; done
    echo "the driver didn't load"; exit 1
fi
shift
[ -e $fifo.out ] || { echo "open the app first"; exit 1; }
# What it said since the last look. A menu lists its items a moment after the command that opens it.
from=$(wc -l <$fifo.out)
said() {
    local new; new=$(tail -n +$((from + 1)) $fifo.out); [ -z "$new" ] && return
    from=$((from + $(echo "$new" | wc -l))); echo "$new" | grep -v '^\.$'
}
for c in "$@"; do
    kill -0 "$(cat $parts/app.pid)" 2>/dev/null || { echo "the app has ended"; exit 1; }
    case "$c" in "wait "*) sleep "${c#wait }"; said; continue;; esac
    n=$(grep -c '^\.$' $fifo.out)
    echo "$c" >$fifo
    for _ in $(seq 60); do [ "$(grep -c '^\.$' $fifo.out)" -gt "$n" ] && break; sleep 0.05; done
    [ "$(grep -c '^\.$' $fifo.out)" -gt "$n" ] || { echo "no answer to: $c"; exit 1; }
    said
done
exit 0
