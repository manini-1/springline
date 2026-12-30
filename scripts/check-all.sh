#!/bin/bash
# Runs every check there is, in about nine minutes, and shows only what is wrong.
#
#     check-all.sh             everything
#     check-all.sh --accept    also takes the pictures as they are now for the right ones
#     check-all.sh --no-screen  leaves out what needs a real screen, or the macOS that the pictures are from
#
# It works on made-up data with servers of its own. The app in build/ and its data stay as they are.
set -u
cd "$(dirname "$0")/.."
export PATH=$HOME/.blood/bin:$PATH
python3 -c 'import sys; sys.exit(sys.version_info < (3, 14))' 2>/dev/null || {
    echo "The checks need Python 3.14 or newer as python3. Here it is: $(python3 --version 2>&1)"; exit 1
}
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
wrong=0
# The app in build/ and its server, if someone is using them now.
in_use() { pgrep -f "^$PWD/build/Springline.app/" | sort; }
before=$(in_use)

# Runs a step, and shows what it said only when it fails.
step() { # NAME COMMAND...
    local name=$1; shift
    if "$@" >"$out/$name.txt" 2>&1; then echo "ok    $name"; else
        wrong=1; echo "FAIL  $name"
        # First every check that failed, with the part it belongs to, and then what was said last.
        awk '/^# /{part = $2} /FAIL/{print (part ? part ": " : "") $0}' "$out/$name.txt" | sed 's/^/      /'
        grep -v '^ok\|lint\|^FAIL\|^all passed\|^# \|^$' "$out/$name.txt" | tail -40 | sed 's/^/      /'
    fi
}

# What Blood's lint warns of. Its advice is for whoever reads the code, `blood lint` shows both.
lint() { blood lint >"$out/notes.txt" 2>&1 || { grep -v ' advice lint' "$out/notes.txt" | sed 's/ lint\[/ [/'; return 1; }; }

# The menu bar, the toolbar and the like: no warnings, also about what may be nil.
objective_c() {
    for f in app/mac/*.m; do
        clang -std=c23 -fobjc-arc -fsyntax-only -Werror -Wall -Wextra -Wnullable-to-nonnull-conversion \
            -Wno-unused-parameter "$f" || return 1
    done
}

# The built app has its icon in every look that macOS asks for. Without them macOS shows one look, or a grey frame.
icon() {
    local in=build/next/Springline.app/Contents key look looks
    for key in CFBundleIconFile CFBundleIconName; do
        [ "$(plutil -extract $key raw "$in/Info.plist")" = Springline ] || { echo "$key isn't Springline"; return 1; }
    done
    ! grep -l stroke app/icon/Springline.icon/Assets/*.svg || { echo "A line in it is filled, see scripts/icon.sh"; return 1; }
    iconutil -c iconset "$in/Resources/Springline.icns" -o "$out/Springline.iconset" || return 1
    looks=$(assetutil --info "$in/Resources/Assets.car") || return 1
    looks=$(python3 -c 'import json, sys
for a in json.load(sys.stdin)[1:]:
    if a.get("Name") != "Springline": continue
    if a.get("AssetType") == "IconImageStack": print(a["Appearance"])
    if a.get("AssetType") == "Icon Image": print("picture")' <<<"$looks")
    # macOS 15 shows a plain picture. It can't read the looks, so there they can't be checked either.
    grep -qx picture <<<"$looks" || { echo "Assets.car has no picture for macOS 15"; return 1; }
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || return 0
    for look in NSAppearanceNameAqua NSAppearanceNameDarkAqua ISAppearanceTintable; do
        grep -qx $look <<<"$looks" || { echo "Assets.car has no icon for $look"; return 1; }
    done
}

# Whoever gets the app gets the licenses too: Springline's own, and those of what is built into it.
licenses() {
    local it=build/next/Springline.app/Contents/Resources/Licenses.txt word
    for word in "Mosab Anini" "Anomaly" "Unicode, Inc." "Apache License"; do
        grep -q "$word" "$it" || { echo "$it doesn't name $word"; return 1; }
    done
    grep -q "Blood.* $(sed -n 's/.*toolchain: "\(.*\)".*/\1/p' workspace.blood)\." THIRD-PARTY-NOTICES.md || {
        echo "THIRD-PARTY-NOTICES.md is for another Blood than workspace.blood"; return 1
    }
}

# The app was called Headroom at first. Now the word only stands for the room that is left under a limit.
old_name() {
    python3 - <<'P'
import pathlib, re, sys
room = re.compile("|".join((
    r"[Yy]our headroom", r"(line|points?|\$many) of headroom", r"is(?: no)? headroom (?:or not|to draw)", r"its headroom",
    r"[Tt]he headroom (?:itself|in words)", r"to the mark: the headroom", r"points: headroom", r"[Ll]imit\.headroom\b", r"\)\.headroom\(", r"\bheadroom_bar\b", r"is the headroom\.", r">headroom<",
)))
wrong = []
for place in ("app", "client", "core", "docs", "fixtures", "launch", "scripts", "server", "shots", "site", ".github", "AGENTS.md", "README.md", "CONTRIBUTING.md", "SECURITY.md"):
    place = pathlib.Path(place)
    for f in sorted(place.rglob("*")) if place.is_dir() else [place]:
        if not f.is_file() or "__pycache__" in f.parts: continue
        if "headroom" in f.name.lower() and f.name != "headroom_bar.blood": wrong.append(f"{f}: its name")
        # This one checks for it, and the others tell the story.
        if str(f) in ("scripts/check-all.sh", "docs/how-it-was-made.md", "site/public/how.html"): continue
        for at, line in enumerate(f.read_bytes().decode("utf8", "replace").split("\n"), 1):
            if "headroom" in room.sub("", line).lower(): wrong.append(f"{f}:{at}: {line.strip()[:100]}")
print("\n".join(wrong))
sys.exit(bool(wrong))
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
    # Emptied each time, so that nobody looks at an older run's.
    rm -rf build/next/changed && mkdir -p build/next/changed
    diff shots/pictures.sha256 "$out/pictures.sha256" >"$out/changed.txt" && return 0
    for f in $(sed -n 's/^> [0-9a-f]*  //p' "$out/changed.txt"); do cp "$out/pictures/$f" build/next/changed/; done
    if [ "${1:-}" = --accept ]; then cp "$out/pictures.sha256" shots/pictures.sha256; return 0; fi
    echo "These pictures aren't the same as before. See build/next/changed/, and run"
    echo "check-all.sh --accept when they are right. A new macOS can change them all."
    ls build/next/changed; return 1
}

step check blood check
step lint lint
step objective-c objective_c
step bridge python3 scripts/check-bridge.py
step tests blood test
step reading-guide guide
step name old_name
# One after the other: a second build in the same folder cancels the first.
step package scripts/package.sh build/next
step icon icon
step licenses licenses
step picture-tool blood build springline.shots.main -o build/next/parts/shots --release
[ $wrong = 0 ] || exit 1

server=build/next/Springline.app/Contents/MacOS/springline
[ "${1:-}" = --no-screen ] || step pictures pictures "${1:-}" >"$out/1" &
step live python3 scripts/check-live.py $server >"$out/2" &
step faults python3 scripts/check-faults.py $server >"$out/3" &
[ "${1:-}" = --no-screen ] || step window python3 scripts/check-window.py >"$out/4" &
step first-minute python3 scripts/check-first.py $server >"$out/5" &
wait
untouched() { [ "$(in_use)" = "$before" ] || { echo "The app in build/ isn't the same process as before."; return 1; }; }
step untouched untouched >"$out/6"
cat "$out"/[1-6] 2>/dev/null
! grep -qs '^FAIL' "$out"/[1-6]
