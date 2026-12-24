#!/bin/bash
# Runs every check there is, in about a minute and a half, and shows only what is wrong.
#
#     check-all.sh             everything
#     check-all.sh --accept    also takes the pictures as they are now for the right ones
#
# It works on made-up data with servers of its own. The app in build/ and its data stay as they are.
set -u
cd "$(dirname "$0")/.."
export PATH=$HOME/.blood/bin:$PATH
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
wrong=0

# Runs a step, and shows what it said only when it fails.
step() { # NAME COMMAND...
    local name=$1; shift
    if "$@" >"$out/$name.txt" 2>&1; then echo "ok    $name"; else
        wrong=1; echo "FAIL  $name"; grep -v '^ok\|lint' "$out/$name.txt" | tail -40 | sed 's/^/      /'
    fi
}

# The menu bar, the toolbar and the like: no warnings, also about what may be nil.
objective_c() {
    for f in app/mac/*.m; do
        [ "$f" = app/mac/icon.m ] && continue
        clang -std=c23 -fobjc-arc -fsyntax-only -Werror -Wall -Wextra -Wnullable-to-nonnull-conversion \
            -Wno-unused-parameter "$f" || return 1
    done
}

# Blood can't read a C header's numbers, so they are written twice.
same_numbers() {
    python3 - <<'P'
import re, sys
header = dict(re.findall(r"HEADROOM_(\w+) = (\d+)", open("app/mac/headroom_mac.h").read()))
blood = dict(re.findall(r"^priv const (\w+): u32 = (\d+)$", open("app/native.blood").read(), re.M))
wrong = [f"{k}: {v} in native.blood, {header.get(k)} in headroom_mac.h" for k, v in blood.items() if header.get(k) != v]
print("\n".join(wrong))
sys.exit(bool(wrong) or len(blood) < 10)
P
}

# Every excerpt in the reading guide has to be in the code, line by line.
guide() {
    python3 - <<'P'
import pathlib, re, sys
code = "\n".join(p.read_text() for d in ("app", "client", "core", "server") for p in pathlib.Path(d).rglob("*.blood"))
text = pathlib.Path("docs/reading-guide.md").read_text()
gone = [e for e in re.findall(r"```blood\n(.*?)```", text, re.S) if e not in code + "\n"]
gone += [f for f in re.findall(r"`((?:app|client|core|server|scripts)/[\w./-]*)`", text) if not pathlib.Path(f).exists()]
print("\n".join(gone))
sys.exit(bool(gone))
P
}

pictures() {
    shots/shoot.sh "$PWD/build/next/parts/shots" "$out/pictures" || return 1
    (cd "$out/pictures" && shasum -a 256 *.png) >"$out/pictures.sha256"
    if [ "${1:-}" = --accept ]; then cp "$out/pictures.sha256" shots/pictures.sha256; fi
    diff shots/pictures.sha256 "$out/pictures.sha256" >"$out/changed.txt" && return 0
    rm -rf build/next/changed && mkdir -p build/next/changed
    for f in $(sed -n 's/^> [0-9a-f]*  //p' "$out/changed.txt"); do cp "$out/pictures/$f" build/next/changed/; done
    echo "These pictures aren't the same as before. See build/next/changed/, and run"
    echo "check-all.sh --accept when they are right. A new macOS can change them all."
    ls build/next/changed; return 1
}

step check blood check
step objective-c objective_c
step same-numbers same_numbers
step tests blood test
step reading-guide guide
# One after the other: a second build in the same folder cancels the first.
step package scripts/package.sh build/next
step picture-tool blood build headroom.shots.main -o build/next/parts/shots --release
[ $wrong = 0 ] || exit 1

server=build/next/Headroom.app/Contents/MacOS/headroom
step pictures pictures "${1:-}" >"$out/1" &
step live python3 scripts/check-live.py $server >"$out/2" &
step faults python3 scripts/check-faults.py $server >"$out/3" &
step window python3 scripts/check-window.py >"$out/4" &
wait
cat "$out"/[1-4]
! grep -q '^FAIL' "$out"/[1-4]
