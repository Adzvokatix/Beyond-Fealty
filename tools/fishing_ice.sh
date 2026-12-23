#!/usr/bin/env bash
# The order moves six game minutes across an autumn freeze. Both runs
# use the same water, village and weather, including on a paused reload.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Ice logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers 2 --fishing-stats \
        --days "$(awk -v t="$seconds" 'BEGIN {printf "%.15f", t/1440}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}

start=(--world-deer --households --square 1222 1050 0)
run village 1290 "${start[@]}" --day 39
for trial in caught watching; do
    delay=1.3
    if [[ $trial == watching ]]; then delay=1.4; fi
    order=(--load "$tmp/village.castle" --later "$delay" fishing 1231 1004)
    run "$trial" 270 "${order[@]}"
    run "save-$trial" 149 "${order[@]}"
    run "resume-$trial" 121 --load "$tmp/save-$trial.castle"
    cmp "$tmp/$trial.castle" "$tmp/resume-$trial.castle"
    awk -v trial="$trial" '
        /^float:/ && $7==1 && $8=="frozen" {freeze=$3}
        /^float:/ && $7==2 && $8=="frozen" {bad++}
        /^rod:/ {
            k=$5
            if ($6=="TO_RACK") {
                if (freeze && $12==1) bad++
                slot[k]=$12
            } else if ($6=="WATCHING" && slot[k]==1) watching=$3
            else if ($6=="REELING_IN" && slot[k]==1) reeled=$3
            else if ($6=="LANDING" && slot[k]==1) bite=$3
            else if ($6=="DELIVERING" && $14==2) delivered[slot[k]]=$3
            else if ($6=="ON_RACK" && slot[k]==1) returned=$3
        }
        END {
            if (bad || !watching || watching>=freeze || returned<=freeze || !delivered[2]) exit 1
            if (trial=="caught") exit (reeled || !bite || bite>=freeze || delivered[1]<=freeze)
            exit (bite || delivered[1] || reeled<=freeze || delivered[2]<=freeze)
        }
    ' "$tmp/$trial.log"
done
echo 'PASS only the frozen float stopped, the earlier bite came home and both saves matched'

# Spring morning. Neither place is open at the start. On thawing,
# the same permissions let the hunters go back without a new order.
run spring 2250 "${start[@]}" --day 60 --later 0.1 fishing 1231 1004
awk '
    /^float:/ && $8=="frozen" {closed[$7]=$3}
    /^float:/ && $8=="open" && closed[$7] {opened[$7]=$3}
    /^rod:/ && $6=="TO_RACK" {if (!opened[$12] || $3<=opened[$12]) bad++}
    /^rod:/ && $6=="DELIVERING" && $14==2 {n++}
    END {exit (bad || !opened[1] || !opened[2] || n!=2)}
' "$tmp/spring.log"
echo 'PASS two pairs after the thaw without another order'
rm -rf "$tmp"
