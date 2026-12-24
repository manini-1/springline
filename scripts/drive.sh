#!/bin/bash
# Checks the packaged app from inside its own process.
#   scripts/drive.sh open HOME PORT    opens build/Headroom.app on test data
#   scripts/drive.sh do "COMMAND"...   sends commands (see scripts/drive.m) and prints the answers
cd "$(dirname "$0")/.."
fifo=build/parts/drive
if [ "$1" = open ]; then
    clang -dynamiclib -fobjc-arc -Wno-deprecated-declarations scripts/drive.m -o build/parts/drive.dylib \
        -framework AppKit -framework QuartzCore -framework UserNotifications || exit 1
    rm -f $fifo $fifo.out; mkfifo $fifo
    # Not through nohup or env: macOS drops the DYLD setting on its way through them.
    trap '' HUP
    HEADROOM_HOME=$2 HEADROOM_PORT=$3 HEADROOM_DRIVE=$PWD/$fifo DYLD_INSERT_LIBRARIES=$PWD/build/parts/drive.dylib \
        ${APP:-build/Headroom.app}/Contents/MacOS/headroom-app -ApplePersistenceIgnoreState YES >build/parts/app.log 2>&1 &
    echo $! >build/parts/app.pid
    for _ in $(seq 40); do [ -e $fifo.out ] && exit; sleep 0.1; done
    echo "the driver didn't load"; exit 1
fi
shift
[ -e $fifo.out ] || { echo "open the app first"; exit 1; }
for c in "$@"; do
    kill -0 "$(cat build/parts/app.pid)" 2>/dev/null || { echo "the app has ended"; exit 1; }
    case "$c" in "wait "*) sleep "${c#wait }"; continue;; esac
    n=$(grep -c '^\.$' $fifo.out); from=$(wc -l <$fifo.out)
    echo "$c" >$fifo
    for _ in $(seq 60); do [ "$(grep -c '^\.$' $fifo.out)" -gt "$n" ] && break; sleep 0.05; done
    [ "$(grep -c '^\.$' $fifo.out)" -gt "$n" ] || { echo "no answer to: $c"; exit 1; }
    tail -n +$((from + 1)) $fifo.out | grep -v '^\.$'
done
exit 0
