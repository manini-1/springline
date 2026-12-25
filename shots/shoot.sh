#!/bin/bash
# Draws every screen into a folder, several at a time: shoot.sh BINARY FOLDER [NAME...]
set -u
cd "$(dirname "$0")"
bin=$1 out=$2
shift 2
mkdir -p "$out"
shot() { # NAME POSE [W H]
  python3 ../scripts/sample_day.py "$2" > "$out/$1.json" && "$bin" "$out/$1.json" "$out/$1.png" "${3:-1060}" "${4:-740}" || touch "$out/$1.failed"
  rm -f "$out/$1.json"
}
all='limits {}
last {"last":true}
tokens {"screen":"tokens"}
tokens-30 {"screen":"tokens","days":30,"by":"model"}
tokens-today {"screen":"tokens","days":1,"by":"project"}
tokens-table {"screen":"tokens","table":true}
tokens-all {"screen":"tokens","days":0}
tokens-all-table {"screen":"tokens","days":0,"table":true,"reading":true}
tokens-all-tip {"screen":"tokens","days":0,"hover":40}
tokens-tip {"screen":"tokens","hover":5}
first {"first":true}
down {"down":true}
limit {"out":true}
asking {"asking":true}
limits-dark {"dark":true}
tokens-dark {"dark":true,"screen":"tokens"}
narrow {} 800 740
smallest {} 720 740
smallest-tokens {"screen":"tokens"} 720 740
narrow-tokens {"screen":"tokens"} 800 740
narrow-all {"screen":"tokens","days":0} 800 740
wide {} 1600 900
contrast {"contrast":true}
contrast-dark {"contrast":true,"dark":true,"screen":"tokens"}
first-dark {"first":true,"dark":true}
last-dark {"dark":true,"last":true,"out":true}
pop {"pop":true}
pop-dark {"pop":true,"dark":true}
pop-down {"pop":true,"down":true}
pop-long {"pop":true,"long":true}
hurried {"case":"hurried"}
hurried-left {"case":"hurried","amounts":"left","dark":true} 800 740
hurried-last {"case":"hurried","last":true}
pop-hurried {"pop":true,"case":"hurried"}
pop-hurried-left {"pop":true,"case":"hurried","amounts":"left","dark":true}
long {"long":true}'
# The unusual days, in the window and in the panel.
for day in old unused used_up missing one none; do
  all+=$'\n'"day-$day {\"case\":\"$day\"}"$'\n'"pop-$day {\"case\":\"$day\",\"pop\":true}"
done
# The other looks: their usual and unusual days, an opened limit, and little room.
for look in air instrument companion; do
  while read -r name pose w h; do
    all+=$'\n'"$look$name {\"look\":\"$look\",$pose} ${w:-} ${h:-}"
    [ -z "${w:-}" ] && all+=$'\n'"$look-pop$name {\"look\":\"$look\",\"pop\":true,$pose}"
  done <<< '-today "days":7
-dark "dark":true
-contrast "contrast":true
-down "down":true
-old "case":"old"
-unused "case":"unused"
-used_up "case":"used_up","dark":true
-missing "case":"missing"
-one "case":"one"
-none "case":"none"
-open "open":"codex..weekly" 1060 740
-open-dark "open":"agy.3p.weekly","dark":true 1060 740
-narrow "open":"claude..weekly" 800 560
-smallest "days":7 720 740
-wide "days":7 1600 900
-used "amounts":"used","open":"codex..five_hour"'
done
# Companion's panel names no plans, so a long name changes nothing there.
for look in air instrument companion; do
  all+=$'\n'"$look-long {\"look\":\"$look\",\"long\":true}"
  [ $look = companion ] || all+=$'\n'"$look-pop-long {\"look\":\"$look\",\"pop\":true,\"long\":true}"
done
# Every agent at once, where there is the least room for them.
for look in classic air instrument companion; do
  all+=$'\n'"six-$look {\"look\":\"$look\",\"every\":true} 720 740"
  all+=$'\n'"six-pop-$look {\"look\":\"$look\",\"every\":true,\"pop\":true}"
done
# The page beside the settings, which aren't drawn here, and with as little room as they ever leave it.
for look in classic air instrument companion; do
  all+=$'\n'"beside-$look {\"look\":\"$look\",\"side\":344}"
  all+=$'\n'"least-$look {\"look\":\"$look\",\"every\":true,\"side\":344} 864 740"
done
all+=$'\n''beside-tokens {"screen":"tokens","side":344}'
all+=$'\n''least-tokens {"screen":"tokens","every":true,"side":344} 864 740'
all+=$'\n''least-table {"screen":"tokens","every":true,"table":true,"side":344} 864 740'
all+=$'\n''six-tokens {"screen":"tokens","every":true,"table":true} 720 740'
# The page of each agent, all of it.
for id in claude codex go agy devin zcode; do
  by=project; [ $id = devin ] && by=model
  all+=$'\n'"agent-$id {\"agent\":\"$id\",\"by\":\"$by\",\"every\":true} 1060 1500"
done
for look in air instrument companion; do
  all+=$'\n'"agent-$look {\"look\":\"$look\",\"agent\":\"codex\",\"by\":\"project\"}"
done
all+=$'\n''agent-dark {"agent":"codex","by":"model","dark":true} 1060 1500'
all+=$'\n''agent-least {"agent":"agy","by":"project","every":true,"side":344} 864 1700'
all+=$'\n''agent-smallest {"agent":"codex","by":"project"} 720 740'
all+=$'\n''agent-off {"agent":"zcode","by":"project","every":true,"off":"zcode"} 1060 1200'
all+=$'\n''agent-wrong {"agent":"claude","by":"project","wrong":"claude"} 1060 1500'
all+=$'\n''left {"amounts":"left","open":"codex..five_hour"}'$'\n''pop-left {"amounts":"left","pop":true}'
while read -r name pose w h; do
  [ $# -gt 0 ] && [[ " $* " != *" $name "* ]] && continue
  shot "$name" "$pose" ${w:-} ${h:-} &
  while [ "$(jobs -r | wc -l)" -ge 6 ]; do sleep 0.05; done
done <<< "$all"
wait
for f in "$out"/*.failed; do
  [ -e "$f" ] || continue
  echo "failed: $(basename "$f" .failed)"; bad=1; rm "$f"
done
exit ${bad:-0}
