#!/bin/bash
# A road and a new yard across a deer whose hunter changed trades.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
# Reproduce the pre-delivery opening for the doe shot before the 1.9 hour job change.
tmp=$(mktemp -d)
trap 'echo "Deer clearance logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        "$@" --carcass-stats --duty-stats --log-hours 12 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# Isabel has shot the doe and is on her way to it. Change all
# three hunters' jobs while she still has empty shoulders.
start=(--households --no-rack-delivery --square 1222 1050 0)
run down 120 "${start[@]}" --later 1.9 job 6 Gatherer --later 1.9 job 9 Gatherer --later 1.9 job 10 Gatherer
grep -Eq '^game: .*DOE held by 0 at 1261.834 1055.042 ' "$tmp/down.log"
load=(--load "$tmp/down.castle")
road=("${load[@]}" --later 0.1 road 1256 1055 1268 1055)
# Give the whole hauling crew forestry work. Both lanes should
# advance up to the doe and stop, then finish when help returns.
foresters=()
for worker in 1 2 4 6 8 9 10 11 13 14 15 17 18; do
    foresters+=(--later 0.05 job "$worker" Forester)
done
check_lanes() {
    run waiting 1230 "${load[@]}" "${foresters[@]}" --later 0.1 road 1256 1055 1268 1055 --path-stats
    [[ $(grep -Ec '^path-stats at the end: stretch [56] .*156 footpath, 48 to lay,' "$tmp/waiting.log") = 2 ]]
    run lanes 720 --load "$tmp/waiting.castle" --later 0.1 job 2 Gatherer --later 0.1 job 8 Gatherer --path-stats
    grep -Eq '^game: .*butchered' "$tmp/lanes.log"
    grep -Eq '^path-stats at the end: ALL 6 stretches, .*1496 footpath, 0 to lay,' "$tmp/lanes.log"
}
check_lanes &
lanes=$!
run control 90 "${load[@]}"
grep -Eq '^carcasses: 1 deer killed;' "$tmp/control.log"
[[ $(grep -c '^game:' "$tmp/control.log") = 1 ]]
run yard 90 "${load[@]}" --later 0.1 stockpile-box 1262 1055 0
grep -Eq '^carcasses: 1 deer killed; 1 times .*the longest [1-9][0-9]? s;' "$tmp/yard.log"

# Reload on the approach and with the whole deer over the same shoulders.
run direct 90 "${road[@]}"
run approach 30 "${road[@]}"
helper=$(awk '/^duty: .* want EMPTY holding EMPTY claim EMPTY .*going for the kill/ {print $4;exit}' "$tmp/approach.log")
test -n "$helper"
run carry 20 --load "$tmp/approach.castle"
grep -Eq "^game: .*held by $helper " "$tmp/carry.log"
run finish 40 --load "$tmp/carry.castle"
cmp "$tmp/direct.castle" "$tmp/finish.castle"

# Reassign the first helper too. Only the replacement picks up the doe.
run relay 120 "${road[@]}" --later 0.3 job "$helper" Forester
awk -v helper="$helper" '
    /^duty: .*going for the kill/ && $4==helper {first=1}
    /^duty: .*lifting the deer/ && first && $4!=helper {next_helper=$4}
    /^game: .*held by [1-9]/ && $9==next_helper {lift++}
    END {exit !(lift==1)}
' "$tmp/relay.log"

# Change jobs during the walk home and during butchery. The same two
# reservations, work already done and tool return survive either order.
run home 180 "${start[@]}" --later 2.25 job 6 Gatherer
run cutting 180 "${start[@]}" --later 2.633333333 job 6 Gatherer
cmp "$tmp/home.castle" "$tmp/cutting.castle"
grep -Eq '^duty: .* Isabel .*returning bow and quiver' "$tmp/cutting.log"
for name in direct yard relay home cutting; do
    awk '/^game: .*held by 0 / {down++}
         /^game: .*held by [1-9]/ {lift++}
         /^game: .*butchered$/ {done++}
         END {exit !(down==1 && lift==1 && done==1)}' "$tmp/$name.log"
    grep -Eq '^colony: .*60 meat, 1 hides stored' "$tmp/$name.log"
    grep -Eq '^salt: .*1 deer salted, 0 not, 0 lb of meat lost' "$tmp/$name.log"
done
wait "$lanes"

# Fill the last places while the collector is on the way. He must
# actually carry the doe to level ground. Open a new store later.
full=("${road[@]}" --later 0.3 supply-wood 1200)
run aside 300 "${full[@]}" --later 2 stockpile-box 1245 1048 0 &
aside=$!
run out 92 "${full[@]}"
carrier=$(awk '/^duty: .*WALKING carrying a deer clear/ {print $4;exit}' "$tmp/out.log")
test -n "$carrier"
run resting 13 --load "$tmp/out.castle"
grep -Eq "^duty: .* s $carrier .*PUTTING_DOWN setting a deer down" "$tmp/resting.log"
read -r x y < <(awk '/^game: .*held by 0 / {print $11,$12}' "$tmp/resting.log")
awk -v y="$y" 'BEGIN {exit !(y<1053 || y>1057)}'
run collect 30 --load "$tmp/resting.castle" --later 0.25 stockpile-box 1245 1048 0
collector=$(awk '/^duty: .*going for the kill/ {print $4;exit}' "$tmp/collect.log")
test -n "$collector"
run returned 165 --load "$tmp/collect.castle"
wait "$aside"
cmp "$tmp/aside.castle" "$tmp/returned.castle"
awk '/^game: .*held by 0 / {down++}
     /^game: .*held by [1-9]/ {lift++}
     /^game: .*butchered$/ {done++}
     END {exit !(down==2 && lift==2 && done==1)}' "$tmp/aside.log"
grep -Eq '^salt: .*1 deer salted, 0 not, 0 lb of meat lost' "$tmp/aside.log"

# Leave the second claim before pickup. A new worker needs both places.
run release 240 --load "$tmp/collect.castle" --later 0.05 job "$collector" Forester
awk -v collector="$collector" '/^game: .*held by [1-9]/ {if ($9==collector) bad++;lift++}
     END {exit !(lift==1 && !bad)}' "$tmp/release.log"
grep -Eq '^game: .*butchered$' "$tmp/release.log"

# Send another order through the landing while the carrier is walking.
run divert 155 "${full[@]}" --later 1.533333333333 road 1248 "$y" 1259 "$y"
[[ $(grep -c '^later, .*road planned:' "$tmp/divert.log") = 2 ]]
awk -v x="$x" -v y="$y" '
    /^game: .*held by [1-9]/ {lift++}
    /^game: .*held by 0 / && lift {
        if (($11-x)^2+($12-y)^2 < 4 || ($11>=1248 && $11<=1259 && ($12-y)^2<4)) bad++
        down++
    }
    END {exit !(lift==1 && down==1 && !bad)}
' "$tmp/divert.log"
rm -rf "$tmp"
echo "PASS deer clearance, handover, butchery, both lanes, full stores and redirected loads"
