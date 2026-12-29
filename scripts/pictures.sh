#!/bin/bash
# Takes the pictures of the README from the real app, on made-up data and with letters in place of the agents' icons.
#   scripts/pictures.sh [APP]     needs Python's Pillow, and a display that is on
cd "$(dirname "$0")/.." || exit 1
export APP=${1:-build/next/Springline.app} SPRINGLINE_PARTS=build/parts-pictures
shots=$(mktemp -d)
python3 scripts/sample-server.py "$shots/data" 4793 '{"every":true}' >"$shots/log" 2>&1 &
trap 'kill '$!' 2>/dev/null; rm -rf "$shots"' EXIT
for _ in $(seq 50); do [ -e "$shots/data/client-token" ] && break; sleep 0.1; done

say=("wait 1.5" "wish no-apps" key-window "size 1060 740" "wait 1")
for d in light dark; do
    say+=($d "menu Limits" "wait 1.5" "shot $shots/limits-$d.png" "menu Tokens" "wait 2" "shot $shots/tokens-$d.png")
done
for look in Air Instrument Companion Classic; do
    say+=("menu Settings…" "wait 0.6" "use $look" "wait 0.4" "use Done" "wait 0.6")
    for d in light dark; do
        [ $d = light ] && ground=white || ground=black
        # The panel is glass, so it lies on something plain.
        say+=($d "wait 0.5" tray "wait 2" "back $ground pop" "wait 0.5" "shot $shots/$look-$d.png pop" "back off" tray "wait 0.7")
    done
done
scripts/drive.sh open "$shots/data" 4793 && scripts/drive.sh do "${say[@]}" quit || exit 1

python3 - "$shots" <<'P'
import sys
from PIL import Image, ImageDraw
made = {f"{page}-{d}": (f"{page}-{d}", 1600) for page in ("limits", "tokens") for d in ("light", "dark")}
made |= {f"panel-{d}": (f"Classic-{d}", 760) for d in ("light", "dark")}
made |= {f"look-{look.lower()}": (f"{look}-light", 560) for look in ("Classic", "Air", "Instrument", "Companion")}
for name, (shot, wide) in made.items():
    picture = Image.open(f"{sys.argv[1]}/{shot}.png").convert("RGBA")
    if wide < 1000:
        # The panel alone, without the ground around it: 24 points on each side, and corners of 20 points.
        picture = picture.crop((48, 48, picture.width - 48, picture.height - 48))
        edge, mask = (0, 0, picture.width - 1, picture.height - 1), Image.new("L", picture.size)
        ImageDraw.Draw(mask).rounded_rectangle(edge, 40, fill=255)
        ImageDraw.Draw(picture).rounded_rectangle(edge, 40, outline=(128, 128, 128, 255), width=1)
        picture.putalpha(mask)
    picture = picture.resize((wide, round(picture.height * wide / picture.width)), Image.LANCZOS)
    picture.save(f"docs/pictures/{name}.webp", quality=88, method=6)
P
