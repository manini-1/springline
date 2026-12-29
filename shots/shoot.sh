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
tokens {"screen":"tokens"} 1060 2200
tokens-30 {"screen":"tokens","days":30,"tokens":{"way":"bars","facet":"model"}}
tokens-today {"screen":"tokens","days":1,"tokens":{"way":"sessions","facet":"project"}} 1060 1800
tokens-day {"screen":"tokens","days":1,"every":true,"tokens":{"way":"sessions","pick":[1,1],"session":1}} 1060 2000
tokens-hours {"screen":"tokens","days":1,"tokens":{"way":"bars"}} 1060 900
tokens-hours-tip {"screen":"tokens","days":1,"dark":true,"every":true,"tokens":{"pick":[1,1],"way":"bars","unit":"replies","facet":"project","column_under":14}} 1060 900
lines-30 {"screen":"tokens","days":30,"every":true}
lines-30-dark {"screen":"tokens","days":30,"every":true,"dark":true}
lines-year {"screen":"tokens","days":0,"tokens":{"facet":"model"}}
lines-day {"screen":"tokens","days":1,"tokens":{"column_under":9}} 1060 900
lines-day-dark {"screen":"tokens","days":1,"every":true,"dark":true,"tokens":{"pick":[1,1],"column_under":14}} 1060 900
lines-left {"screen":"tokens","days":30,"every":true,"tokens":{"column_under":0}}
lines-right {"screen":"tokens","days":30,"every":true,"dark":true,"tokens":{"column_under":29}}
lines-one {"screen":"tokens","days":30,"tokens":{"only":["agent=codex"],"facet":"agent","column_under":14}}
lines-two {"screen":"tokens","tokens":{"pick":[1,0]}}
lines-kinds {"screen":"tokens","days":30,"cache":true,"tokens":{"facet":"kind","drag":[8,15]}}
lines-contrast {"screen":"tokens","contrast":true,"every":true}
smallest-lines {"screen":"tokens","days":30,"every":true,"tokens":{"facet":"project","column_under":20}} 720 900
tokens-table {"screen":"tokens","table":true,"tokens":{"facet":"project","listing":"numbers"}} 1060 2200
tokens-year {"screen":"tokens","days":0,"tokens":{"way":"bars","column_under":30}}
tokens-year-table {"screen":"tokens","days":0,"table":true,"reading":true}
tokens-tip {"screen":"tokens","tokens":{"way":"bars","column_under":5}}
tokens-day-tip {"screen":"tokens","tokens":{"day_under":40}}
tokens-range {"screen":"tokens","cache":true,"tokens":{"way":"bars","pick":[40,12],"facet":"kind"}} 1060 2000
reads {"screen":"tokens","cache":true} 1060 2200
reads-dark {"screen":"tokens","cache":true,"dark":true,"every":true,"tokens":{"session":1}} 1060 2700
reads-day {"screen":"tokens","cache":true,"days":1,"every":true,"tokens":{"way":"sessions","pick":[1,1],"session":1}} 1060 2000
reads-year {"screen":"tokens","cache":true,"days":0,"tokens":{"listing":"numbers","day_under":40}} 1060 2200
reads-flow {"screen":"tokens","cache":true,"days":30,"every":true,"tokens":{"listing":"flow","unit":"sessions"}} 1060 2300
reads-smallest {"screen":"tokens","cache":true,"every":true,"tokens":{"pick":[12,2],"only":["agent=codex"],"listing":"numbers"}} 720 2300
reads-agent {"agent":"codex","by":"project","cache":true} 1060 1500
cost {"screen":"tokens","tokens":{"unit":"cost","session":1}} 1060 2700
cost-dark {"screen":"tokens","days":30,"dark":true,"every":true,"tokens":{"unit":"cost","facet":"model","listing":"numbers","column_under":14}} 1060 2300
cost-how {"screen":"tokens","days":30,"every":true,"tokens":{"prices":true}} 1060 1500
cost-how-dark {"screen":"tokens","days":0,"dark":true,"tokens":{"prices":true,"unit":"cost","facet":"kind"}} 1060 1500
cost-table {"screen":"tokens","table":true,"tokens":{"unit":"cost","listing":"numbers","facet":"project"}} 1060 2200
cost-day {"screen":"tokens","days":1,"every":true,"tokens":{"unit":"cost","way":"sessions","pick":[1,1],"session":1}} 1060 2000
cost-hours {"screen":"tokens","days":1,"tokens":{"unit":"cost","way":"bars","facet":"kind","pick":[1,1],"column_under":14}} 1060 900
cost-flow {"screen":"tokens","days":30,"every":true,"tokens":{"unit":"cost","listing":"flow"}} 1060 2300
cost-smallest {"screen":"tokens","table":true,"every":true,"tokens":{"unit":"cost","listing":"numbers","prices":true}} 720 2900
cost-unknown {"screen":"tokens","days":30,"tokens":{"unit":"cost","only":["agent=agy"],"facet":"model","prices":true}} 1060 2300
cost-agent {"agent":"agy","by":"model","days":30} 1060 1500
cost-agent-how {"agent":"agy","by":"model","days":30,"gap":true,"tokens":{"prices":true}} 1060 1900
cost-agent-least {"agent":"agy","by":"model","days":30,"gap":true,"dark":true,"side":344,"tokens":{"prices":true}} 864 2400
tokens-drag {"screen":"tokens","days":30,"tokens":{"way":"bars","drag":[8,15],"unit":"sessions"}}
tokens-codex {"screen":"tokens","days":30,"tokens":{"only":["agent=codex"],"facet":"project","session":1,"limit":"codex..weekly"}} 1060 2700
tokens-flow {"screen":"tokens","days":30,"every":true,"tokens":{"listing":"flow"}} 1060 2300
tokens-followed {"screen":"tokens","days":30,"dark":true,"tokens":{"listing":"flow","only":["project=storefront"]}} 1060 2300
tokens-all {"screen":"tokens","every":true,"tokens":{"all":true,"order":"longest","find":"shop"}} 1060 2700
tokens-nothing {"screen":"tokens","days":1,"tokens":{"pick":[100,100]}}
tokens-empty {"screen":"tokens","case":"none"}
tokens-long {"screen":"tokens","long":true,"tokens":{"facet":"project"}} 720 2300
first {"first":true}
first-folders {"first":true,"moment":"folders","every":true}
first-nobody {"first":true,"nobody":true}
first-reading {"screen":"tokens","moment":"reading"}
first-ready {"screen":"tokens","moment":"ready"}
first-unread {"screen":"tokens","moment":"unread"}
first-smallest {"first":true,"every":true} 720 520
first-reading-smallest {"screen":"tokens","moment":"reading","look":"companion","dark":true} 720 900
first-ready-smallest {"screen":"tokens","moment":"ready","look":"air"} 720 740
down {"down":true}
limit {"out":true}
asking {"asking":true}
limits-dark {"dark":true}
tokens-dark {"dark":true,"screen":"tokens"} 1060 2200
narrow {} 800 740
smallest {} 720 740
smallest-tokens {"screen":"tokens"} 720 2300
narrow-tokens {"screen":"tokens"} 800 740
narrow-year {"screen":"tokens","days":0} 800 740
wide {} 1600 900
contrast {"contrast":true}
contrast-dark {"contrast":true,"dark":true,"screen":"tokens","tokens":{"way":"bars"}}
first-dark {"first":true,"dark":true}
first-nobody-dark {"first":true,"nobody":true,"dark":true} 720 740
first-reading-dark {"screen":"tokens","moment":"reading","dark":true,"look":"instrument"}
first-ready-dark {"screen":"tokens","moment":"ready","dark":true}
last-dark {"dark":true,"last":true,"out":true}
pop {"pop":true}
pop-dark {"pop":true,"dark":true}
pop-down {"pop":true,"down":true}
pop-long {"pop":true,"long":true}
pop-done {"pop":true,"check":"done"}
pop-undone {"pop":true,"check":"OpenCode","case":"refused","every":true}
hurried {"case":"hurried"}
hurried-left {"case":"hurried","amounts":"left","dark":true} 800 740
hurried-last {"case":"hurried","last":true}
pop-hurried {"pop":true,"case":"hurried"}
pop-hurried-left {"pop":true,"case":"hurried","amounts":"left","dark":true}
long {"long":true}'
# The unusual days, in the window and in the panel.
for day in old unused used_up missing refused failed checking one none; do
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
  all+=$'\n'"refused-$look {\"look\":\"$look\",\"every\":true,\"case\":\"refused\"}"
  all+=$'\n'"refused-pop-$look {\"look\":\"$look\",\"every\":true,\"case\":\"refused\",\"pop\":true}"
  all+=$'\n'"failed-pop-$look {\"look\":\"$look\",\"case\":\"failed\",\"pop\":true}"
done
# The page beside the settings, which aren't drawn here, and with as little room as they ever leave it.
for look in classic air instrument companion; do
  all+=$'\n'"beside-$look {\"look\":\"$look\",\"side\":344}"
  all+=$'\n'"least-$look {\"look\":\"$look\",\"every\":true,\"side\":344} 864 740"
done
all+=$'\n''beside-tokens {"screen":"tokens","tokens":{"way":"bars"},"side":344}'
all+=$'\n''least-tokens {"screen":"tokens","every":true,"side":344} 864 2300'
all+=$'\n''least-reads {"screen":"tokens","cache":true,"every":true,"side":344,"tokens":{"pick":[12,2]}} 864 2300'
all+=$'\n''least-far {"screen":"tokens","every":true,"side":344,"tokens":{"pick":[363,350],"unit":"sessions","listing":"numbers","sort":4,"only":["agent=claude"]}} 864 1500'
all+=$'\n''least-cost {"screen":"tokens","every":true,"table":true,"side":344,"tokens":{"unit":"cost","listing":"numbers","prices":true}} 864 3000'
all+=$'\n''least-table {"screen":"tokens","every":true,"table":true,"side":344,"tokens":{"listing":"numbers"}} 864 2300'
all+=$'\n''six-tokens {"screen":"tokens","every":true,"days":1,"tokens":{"way":"sessions","listing":"flow","pick":[2,2]}} 720 2300'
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
all+=$'\n''plans {"screen":"tokens","days":30,"every":true,"pays":{"claude":[[100,"month"]],"codex":[[20,"month"]],"go":[[10,"month"]],"agy":[[19.99,"month"]],"devin":[[20,"month"]],"zcode":[[80,"month"]]}} 1060 2600'
all+=$'\n''plans-dark {"screen":"tokens","days":30,"every":true,"dark":true,"pays":{"claude":[[100,"month"]],"codex":[[20,"month"]],"go":[[10,"month"]],"agy":[[19.99,"month"]],"devin":[[20,"month"]],"zcode":[[80,"month"]]}} 1060 2600'
all+=$'\n''plans-small {"screen":"tokens","days":30,"every":true,"pays":{"claude":[[100,"month"]],"codex":[[20,"month"]],"go":[[10,"month"]],"agy":[[19.99,"month"]],"devin":[[20,"month"]],"zcode":[[80,"month"]]}} 720 2600'
all+=$'\n''plans-least {"screen":"tokens","days":30,"every":true,"dark":true,"side":344,"pays":{"claude":[[100,"month"]],"codex":[[20,"month"]],"go":[[10,"month"]],"agy":[[19.99,"month"]],"devin":[[20,"month"]],"zcode":[[80,"month"]]}} 864 3000'
all+=$'\n''plans-three {"screen":"tokens","days":7,"pays":{"claude":[[100,"month"]],"codex":[[200,"month"]],"agy":[[199.99,"year"]]}} 1060 2300'
all+=$'\n''plans-one {"screen":"tokens","days":30,"pays":{"claude":[[200,"month"]]}} 1060 2300'
all+=$'\n''plans-changed {"screen":"tokens","days":30,"pays":{"codex":[[200,"month",9],[20,"month"]]},"tokens":{"only":["agent=codex"]}} 1060 2300'
all+=$'\n''plans-none {"screen":"tokens","days":30} 1060 2300'
all+=$'\n''agent-to-go {"agent":"zcode","by":"project","every":true,"pays":{"zcode":[[80,"month"]]}} 1060 1500'
all+=$'\n''agent-paid {"agent":"codex","by":"project","every":true,"pays":{"codex":[[200,"month"]]}} 1060 1500'
all+=$'\n''agent-paid-dark {"agent":"codex","by":"project","every":true,"dark":true,"pays":{"codex":[[200,"month"]]}} 720 1700'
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
