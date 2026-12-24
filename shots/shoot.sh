#!/bin/bash
# Draws every screen into a folder, several at a time: shoot.sh BINARY FOLDER [NAME...]
set -u
cd "$(dirname "$0")"
bin=$1 out=$2
shift 2
mkdir -p "$out"
shot() { # NAME POSE [W H]
  python3 ../scripts/sample_day.py "$2" > "$out/$1.json" && "$bin" "$out/$1.json" "$out/$1.png" "${3:-1060}" "${4:-740}" || echo "failed: $1"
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
sources {"screen":"sources","expand":"claude"}
sources-agy {"screen":"sources","expand":"agy"}
sources-reading {"screen":"sources","expand":"agy","reading":true}
first {"first":true}
down {"down":true}
limit {"out":true}
asking {"asking":true}
limits-dark {"dark":true}
tokens-dark {"dark":true,"screen":"tokens"}
narrow {} 800 740
narrow-tokens {"screen":"tokens"} 800 740
narrow-all {"screen":"tokens","days":0} 800 740
wide {} 1600 900
contrast {"contrast":true}
contrast-dark {"contrast":true,"dark":true,"screen":"tokens"}
first-dark {"first":true,"dark":true}
sources-dark {"dark":true,"screen":"sources","expand":"go"}
last-dark {"dark":true,"last":true,"out":true}
narrow-sources {"screen":"sources","expand":"claude"} 800 740
pop {"pop":true} 320 320
pop-dark {"pop":true,"dark":true} 320 320
pop-down {"pop":true,"down":true} 320 320
pop-long {"pop":true,"long":true} 320 320
long {"long":true}'
# The unusual days, in the window and in the panel.
for day in old unused used_up missing one none; do
  all+=$'\n'"day-$day {\"case\":\"$day\"}"$'\n'"pop-$day {\"case\":\"$day\",\"pop\":true} 320 320"
done
while read -r name pose w h; do
  [ $# -gt 0 ] && [[ " $* " != *" $name "* ]] && continue
  shot "$name" "$pose" ${w:-} ${h:-} &
  while [ "$(jobs -r | wc -l)" -ge 6 ]; do sleep 0.05; done
done <<< "$all"
wait
