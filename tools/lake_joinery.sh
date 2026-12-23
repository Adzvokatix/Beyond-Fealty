#!/usr/bin/env bash
# Orders from a real workshop. Follow two logs through each fitting
# and change the second order while the load is on the road.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Lake joinery evidence kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --fishing-stats \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f", s/1440}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -10 "$tmp/$name.log"; return 1; }
}
resume() {
    local name=$1 source=$2 seconds=$3
    shift 3
    run "$name" "$seconds" --load "$tmp/$source.castle" --hands-stats --tool-stats "$@"
}
expect() {
    grep -Eq "$2" "$tmp/$1.log" || { echo "Missing in $1, $2" >&2; return 1; }
}

run huts 10080 --world-deer --households --square 1786 820 0 \
    --later 0.05 fisher-hut 1802 798 0 --later 0.2 fisher-hut 1811 800 7
run shop 12600 --load "$tmp/huts.castle" --later 0.05 stockyard-box 1786 837 0 \
    --later 0.1 housing-pull 1753 808 1775 830 2 --later 0.15 craft-quarter 1760 823 \
    --later 0.16 craft-quarter 1768 815
expect shop 'carpenter Cecily'
if grep -q '^lake rack:' "$tmp/shop.log"; then
    echo 'A fitting appeared before the supply run'
    exit 1
fi
resume complete shop 2880 --lake-walk --pallet-stats
expect complete '^lake rack: house 1 installed$'
expect complete '^lake rack: house 2 installed$'
expect complete '^lake walk: PASS 2 huts, 48 exact legs$'
expect complete '^lake post: house 1 paused FALSE worker 6 Isabel AS_FISHER home 1 owner 6 pallet TRUE$'
expect complete '^lake post: house 2 paused FALSE worker 10 Alys AS_FISHER home 2 owner 10 pallet TRUE$'
expect complete '^household: .* member 6 Isabel .* home 1 bed TRUE .* SLEEPING asleep$'
expect complete '^household: .* member 10 Alys .* home 2 bed TRUE .* SLEEPING asleep$'
# Both orientations use their own stance at the foot. Check the straw
# enters the bed on the tick after the final stroke, only once per hut.
awk '
/^pallet work:/ && $11 == "house" && ($12 == 1 || $12 == 2) {
    if ($14 != 2 || $16 != $18 || $34 != -0.53) exit 1
    if ($20 == 1) {
        if (++made[$12] != 1 || due || ($12 == 1 ? $10 != 6 : $10 != 10)) exit 1
        if ($12 == 1 && ($26 != 1800.3000 || $27 != 797.7000 || $30 != $26 || $31 != $27-1)) exit 1
        if ($12 == 2 && ($26 != 1809.5859 || $27 != 800.9899 || $30 != 1808.8788 || $31 != 800.2828)) exit 1
        due=$4+1
        before=$18
    }
}
/^pallet straw:/ && due {
    if ($4 != due || $8 != before || $10 != before+2) exit 1
    due=0
    ++paid
}
END {if (made[1]!=1 || made[2]!=1 || due || paid!=2) exit 1}
' "$tmp/complete.log"
awk '
/^bench: .* MAKE_SMOKING_RACK staged / {
    if ($6 == 1 && !paid) paid=$2
    if ($6 == 2 && last != 2) ++orders
    last=$6
}
/^smoking rack:/ {
    if ($5 == "SETTING_TABLE" && $11 == 1 && !fit) fit=$3+1
    if ($5 == "CARRYING_TABLE" && $11 == 2 && !road) road=$3+10
    if ($5 == "SETTING_TABLE" && $11 == 2 && !last_fit) last_fit=$3
}
END {
    if (orders != 2 || !paid || fit <= paid || road <= fit || last_fit <= road+6) exit 1
    print paid, fit, road
}' "$tmp/complete.log" >"$tmp/times"
read -r paid fit road <"$tmp/times"
resume paid shop "$paid"
resume fitting paid "$((fit-paid))"
resume road fitting "$((road-fit))"
resume restart road "$((2880-road))"
expect fitting '^bench: 0 s MAKE_SMOKING_RACK staged 1 '
expect road '^smoking rack: 0 s SETTING_TABLE .* home 1 '
expect restart '^smoking rack: 0 s CARRYING_TABLE .* home 2 '
cmp "$tmp/complete.castle" "$tmp/restart.castle"
echo 'Two real commissions. The saves match after stops at the trestle, during fitting and on the road.'

# In the default order both pallets can finish within a single
# second. Send Matilda to forestry and follow the replacement hand.
# Keep the same 20 Hz clock for both sides of the comparison.
resume standin fitting 230 --pallet-stats --later 0 job 13 Forester
mid=$(awk '/^pallet work:/ && $12==1 {
    if (s && $6==s+1 && progress>0 && progress<1) {print s; exit}
    s=$6; progress=$20
}' "$tmp/standin.log")
test -n "$mid"
resume making fitting "$mid" --pallet-stats --later 0 job 13 Forester
resume unfolding making "$((230-mid))" --pallet-stats
tick=$(awk '/^pallet work:.* second 0 / {print $4; exit}' "$tmp/unfolding.log")
test -n "$tick"
diff <(grep "^pallet work: tick $tick " "$tmp/standin.log" | sed 's/ second [0-9]* / second 0 /') \
     <(grep "^pallet work: tick $tick " "$tmp/unfolding.log")
cmp "$tmp/unfolding.castle" "$tmp/standin.castle"
echo 'Two postings and two beds. The first pallet resumed in the same pose and both workers slept at home.'

# Leave the household together even if its only eligible worker
# takes the job. Pause, reassignment and death all keep the pallet.
resume family fitting 110 --later 0 job 6 Porter --later 0 job 10 Porter \
    --later 0 job 9 Porter --later 0 job 1 Hunter
expect family '^lake post: house 1 paused FALSE worker 1 Osric AS_FISHER home 0 owner 0 pallet FALSE$'
expect family '^household: 1 member 19 Aldric YOUNG_CHILD .* home 0 bed TRUE '
resume hold complete 50 --raze 1 0.2
expect hold '^raze: house 1 .* not marked: it is lived in'
resume sleep complete 6 --later 0.05 pause-hut 1802 798
expect sleep '^lake post: house 1 paused TRUE worker 0 owner 6 pallet TRUE$'
resume rise sleep 480
expect rise '^lake post: house 1 paused TRUE worker 0 owner 0 pallet TRUE$'
resume through complete 486 --later 0.05 pause-hut 1802 798
cmp "$tmp/rise.castle" "$tmp/through.castle"
resume reopen rise 15 --later 0.05 reopen-hut 1802 798
expect reopen '^lake post: house 1 paused FALSE worker 6 Isabel AS_FISHER home 1 owner 6 pallet TRUE$'
resume sudden sleep 450 --later 0.05 reopen-hut 1802 798
expect sudden '^lake post: house 1 paused FALSE worker 6 Isabel AS_FISHER home 1 owner 6 pallet TRUE$'
resume lost complete 7 --later 0.05 strike-down 6
expect lost '^lake post: house 1 paused FALSE worker 0 owner 0 pallet TRUE$'
resume taken lost 480
expect taken '^lake post: house 1 paused FALSE worker 9 Roger AS_FISHER home 1 owner 9 pallet TRUE$'
expect taken '^lake post: house 2 paused FALSE worker 10 Alys AS_FISHER home 2 owner 10 pallet TRUE$'
resume transfer complete 480 --later 0.05 job 6 Porter --later 0.1 job 10 Forester
test "$(grep -c '^lake post: .* worker 9 Roger AS_FISHER .* owner 9 pallet TRUE$' "$tmp/transfer.log")" = 1
test "$(grep -c '^lake post: .* worker 0 owner 0 pallet TRUE$' "$tmp/transfer.log")" = 1
echo 'The family stayed together. Sleeping residents, successors and daytime workers respected the order.'

resume return road 300 --raze 2 0.1
expect return '^joinery: .* MAKE_SMOKING_RACK INCOMING 3 hand [1-9]'
expect return '^joinery: .* MAKE_SMOKING_RACK STORED 3 hand 0'
resume clear return 4800
expect clear '^razed: 1 taken down; 2 logs and 13 sheaves'
expect clear '^joinery: 4800 s MAKE_SMOKING_RACK STORED 2 hand 0'
resume reuse clear 6000 --later 0.05 fisher-hut 1811 800 7
expect reuse '^joinery: .* MAKE_SMOKING_RACK RESERVED 2 hand [1-9]'
expect reuse '^lake rack: house 4 installed$'
expect reuse '^lake rack: house 1 installed$'
if grep -Eq '^bench: .* MAKE_SMOKING_RACK |^joinery: 6000 s MAKE_SMOKING_RACK ' "$tmp/reuse.log"; then
    echo 'Duplicate order or leftover parcel after reusing the packed rack'
    exit 1
fi
echo 'The stored parcel followed the warehouse when the houses were renumbered. The replacement hut took that parcel.'

resume salvage complete 5760 --later 0.1 pause-hut 1802 798 --raze 1 8.0
expect salvage '^razed: 1 taken down; 3 logs and 13 sheaves'
expect salvage '^lake rack: house 1 installed$'
echo 'Dismantling the fitted hut recovered one more log and left the other rack installed.'
source tools/lake_trip.sh
python3 tools/lake_reject.py fishing "$tmp"
echo 'Sixteen inconsistent catch, carrier and rod records refused.'
python3 tools/lake_reject.py joinery "$tmp"
echo 'Thirteen inconsistent fitting and staffing records refused.'
rm -rf "$tmp"
