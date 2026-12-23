#!/usr/bin/env bash
# A permission and the ordinary starting supplies. Every fish consumed
# or left in the kitchen must have a corresponding catch at the bank.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Angling logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers 2 --fishing-stats \
        --days "$(awk -v t="$seconds" 'BEGIN {printf "%.15f", t/1440}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
start=(--world-deer --households --square 1222 1050 0 --later 0.1 fishing 1231 1004)

# The order ends at second 696, after both catches but before a
# second outing. Resume on the 30-second edited-ground boundaries.
run full 1620 "${start[@]}" --later 11.6 no-fishing 1231 1004 &
first=$!
run bank 660 "${start[@]}"
run line 30 --load "$tmp/bank.castle"
grep -q 'WATCHING hand 6 bank 1 place 2 fish 0' "$tmp/line.log"
grep -q 'TO_BANK hand 9 bank 1 place 1 fish 0' "$tmp/line.log"
run home 930 --load "$tmp/line.castle" --later 0.1 no-fishing 1231 1004
wait "$first"
cmp "$tmp/full.castle" "$tmp/home.castle"
grep -q 'DELIVERING hand 6 bank 0 place 0 fish 2' "$tmp/home.log"
grep -q 'LANDING hand 9 bank 0 place 0 fish 0' "$tmp/home.log"
grep -q '^fish: 0 stored, 4 put in the pot' "$tmp/full.log"
test "$(grep -c ' ON_RACK hand 0' "$tmp/full.log")" -eq 2
# Track both loans independently. Hand-off to the kitchen can occur
# during the other hunter's return, before the next status print.
awk '
    $1=="rod:" {
        k=$5; step=$6; hand=$8; place=$12; n=$14
        if (step=="DROPPED" || step=="REELING_IN") bad++
        if (step=="TO_RACK") {
            if (!hand || !place || $10!=1 || owner[k] || active[hand] || occupied[place]) bad++
            active[hand]=1; occupied[place]=1; owner[k]=hand; slot[k]=place
        } else if (step=="ON_RACK") {
            if (hand || last[k]!="PUTTING_BACK") bad++
            active[owner[k]]=0; owner[k]=0; returns++
        } else if (!hand || owner[k]!=hand) bad++
        if (step=="WATCHING") {
            if (last[k]!="CASTING" || slot[k]!=place || n) bad++
            watching[k]=1
            if (watching[1] && watching[2]) both=1
        }
        if (step=="LANDING") {
            if (!watching[k] || n) bad++
            watching[k]=0; occupied[slot[k]]=0
        }
        if (step=="DELIVERING") {
            if (last[k]!="LANDING" || n!=2) bad++
            brought+=n
        }
        last[k]=step
    }
    END { if (bad || !both || returns<2 || owner[1] || owner[2] || brought!=returns*2) exit 1 }
' "$tmp/full.log"

# At second 670 both anglers have cast and neither has hooked a fish.
run withdraw 150 --load "$tmp/bank.castle" --later 0.17 no-fishing 1231 1004 &
cancel=$!
run change 150 --load "$tmp/bank.castle" --later 0.17 job 6 Gatherer --later 0.6 no-fishing 1231 1004
wait "$cancel"
for name in withdraw change; do
    grep -q 'fishing withdrawn at bank 1' "$tmp/$name.log"
    test "$(grep -c ' ON_RACK hand 0' "$tmp/$name.log")" -eq 2
done
test "$(grep -c ' REELING_IN ' "$tmp/withdraw.log")" -eq 2
if grep -Eq ' LANDING | DELIVERING |^fish:|^catch:' "$tmp/withdraw.log"; then
    echo 'FAIL earned fish after withdrawal' >&2
    exit 1
fi
grep -q 'Isabel is now gatherer' "$tmp/change.log"
grep -q ' REELING_IN hand 6' "$tmp/change.log"
grep -q ' DELIVERING hand 9 bank 0 place 0 fish 2' "$tmp/change.log"
grep -q '^fish: 0 stored, 2 put in the pot' "$tmp/change.log"
grep -E '^fish:|^state:' "$tmp/full.log"
echo 'PASS separate rods and casts, two restarts, withdrawal and a new job'
# A builder's call while the first batch is still raw. The cook has a
# ladle in hand. Finish the pot before giving that tool back to the rack.
run supper 1800 "${start[@]}" --winter-store 10 --reserve meat 60 \
    --stockyard-box 1222 1030.5 4 --housing-pull 1236 1050 1296 1050 2 \
    --housing-pull 1222 1064 1222 1090 2 --later 24 stable-box 1206.5 1050 2 --hands-stats
awk '
    /^kitchen: tick .* TIP_FOOD RIVER_FISH/ && !cook { cook=$4 }
    /^later, after 24[.]0 h: stable put down/ && cook { ordered=1 }
    /^kitchen: tick .* STIR_POT/ && $4==cook && ordered { stirred=1 }
    /^holding: tick .* RETURNED LADLE/ && $4==cook && !stirred { left=1 }
    END {
        if (!ordered || !stirred || left) exit 1
        print "PASS", cook, "kept the ladle to stir the meal after the stable was ordered"
    }
' "$tmp/supper.log"
rm -rf "$tmp"
