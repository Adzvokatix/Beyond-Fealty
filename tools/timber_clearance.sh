#!/bin/bash
# Orders across timber already down, and felling along a new road.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
# Reproduce the pre-delivery opening for the exact five-log roadside stack.
tmp=$(mktemp -d)
trap 'echo "Timber clearance logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        "$@" --duty-stats --log-hours 12 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# A crew marks two lanes through Cecily's five remaining logs. At
# capacity, carry them to a common stack near the road. Put another
# road through that stack while two of the helpers are still coming.
run night 1080 --households --no-rack-delivery --square 1222 1050 0
cut=(--load "$tmp/night.castle" --timber-stats --later 0.1 wood-reserve 80)
lanes=(--later 5.1 road 1220 1032.5 1232 1032.5)
second_road=(--later 5.5 road 1218 1036.25 1230 1036.25)
filled=("${cut[@]}" --later 5.09 supply-wood 1200 "${lanes[@]}")
run restack 480 "${filled[@]}" &
restack=$!
run direct 480 "${cut[@]}" "${lanes[@]}"
wait "$restack"
run blocked 480 "${filled[@]}" --no-timber-clearance &
blocked=$!
run redirect 480 "${filled[@]}" "${second_road[@]}"
wait "$blocked"
# The old crew surfaced the road under the stack.
grep -Eq '^logs: .* owner 12 at 1225\.[0-9]+ 1032\.[0-9]+ .*road TRUE to lay 0 ' "$tmp/blocked.log"
for name in direct restack redirect; do
    awk '
        /^later, .*road planned:/ {length_m+=24}
        /^logs:/ && int($8)==1225 && int($9)==1032 && $13=="TRUE" {
            if ($6!=12 || !$16 || $18=="FOOTPATH") bad++
            if ($11==5) first=1
            # Two carriers sometimes lift in the same sampled second.
            if (first && $11<=2) last=1
            if ($16<length_m) nearby=1
        }
        /^logs: 480 / {if ($13=="TRUE" || $16) bad++; else done=1}
        END {if (bad || !first || !last || !nearby || !done) exit 1}
    ' "$tmp/$name.log"
done
# Start after Joan's unrelated tree falls, before anyone lifts from the
# marked stack. Once the logs are together the crew can use them again.
first=
for name in restack redirect; do
    move=$(awk -v first="$first" '
        /^duty: .*carrying a log clear of the site$/ && $9!="EMPTY" {bad++}
        /^request:/ && $2>=315 && !joined {
            if ($2==315) {total=$21; other=$29-5}
            if ($20!="have" || $21!~/^[0-9]+$/ || $21!=total || $28!="lying" || $29!~/^[0-9]+$/) bad++
            lying[$2]=$29
        }
        /^logs:/ && $2>=315 && $6==12 && (!joined || $2==joined) {
            point=$8 "," $9
            down[$2]+=$11
            if ($13=="TRUE") {
                road[$2]+=$11
                if ($2==315 && $11==5) waiting=1
                if (!crossed && point==first && $16>0 && $18!="FOOTPATH") crossed=$2
            } else if ($13=="FALSE" && $11==5) {
                if ($18!="GRASS" || point==first) bad++
                joined=$2
                place=point
            }
        }
        END {
            for (s=315;s<=joined;s++) {
                if (!(s in lying) || down[s]>5 || lying[s]!=other+down[s]) bad++
                if (!pause && down[s]==3 && road[s]>0 && road[s]<3) pause=s
            }
            if (bad || !waiting || !joined || !pause || (first && (!crossed || crossed>pause))) {
                print FILENAME, "failed to clear and regroup the five logs" >"/dev/stderr"
                exit 1
            }
            print pause, joined, place, total
        }
    ' "$tmp/$name.log")
    read -r split joined first total <<<"$move"

    # A pickup can leave the worker walking with the same gear, with
    # no duty line. Reload prints every worker at second zero. Confirm
    # two distinct carriers there, even if one is already setting down.
    extra=()
    if [ "$name" = redirect ]; then extra=("${second_road[@]}"); fi
    run "$name-half" "$split" "${filled[@]}" "${extra[@]}"
    run "$name-finish" "$((480-split))" --load "$tmp/$name-half.castle" --timber-stats
    awk -v total="$total" '
        /^request: 0 / && $21==total {loaded=1}
        /^logs: 0 / && $6==12 {down+=$11; if ($13=="TRUE") road+=$11}
        /^duty: 0 / && / WALKING carrying a log clear of the site$/ {walking++}
        /^duty: 0 / && / (WALKING carrying a log clear of|PUTTING_DOWN stacking a log beside) the site$/ {
            if ($9!="EMPTY" || carrier[$4]++) bad++
            carried++
        }
        END {
            if (bad || !loaded || down!=3 || !road || road==3 || !walking || carried!=2) {
                print FILENAME, "expected two carriers and three logs on the ground at reload" >"/dev/stderr"
                exit 1
            }
        }
    ' "$tmp/$name-finish.log"
    cmp "$tmp/$name-finish.castle" "$tmp/$name.castle"
    echo "$name matched from two carriers at $split s. Five logs reunited at $first after $joined s."
done

# A diagonal plot opens usable places after the square fills. Removing
# both lanes before pickup leaves the disputed timber where it lay.
run withdrawn 390 "${filled[@]}" --later 5.12 remove-path 1225.5 1032.5 &
withdrawn=$!
run woodlot 456 "${cut[@]}" --later 5.09 supply-wood 1200 --later 5.1 stockpile-box 1225.5 1032.5 3
wait "$withdrawn"
grep -q '^later, .*path removed: 24 m' "$tmp/withdrawn.log"
grep -Eq '^logs: 390 .* owner 12 at 1225\.[0-9]+ 1032\.[0-9]+ count 5 road FALSE to lay 0 ground GRASS$' "$tmp/withdrawn.log"
grep -q '^later, .*stockpile put down: 91 places' "$tmp/woodlot.log"
# The other foresters can have new piles away from this plot.
awk '/^logs:/ && $6==12 && int($8)==1225 && int($9)==1032 {
        if ($2==306 && $11==5) found=1
        if ($2==456) blocked=1
     }
     /^request: 456 / {finished=1}
     END {exit !found || !finished || blocked}' "$tmp/woodlot.log"
echo "The crew cleared a diagonal stockpile and left the timber on a cancelled road alone."

# When the trees come down after the order, aim away from the lane
# before the logs land. Split the replay while some trees still stand.
avenue=(--load "$tmp/night.castle" --timber-stats --later 0.01 road 1212 1041 1130 1041)
run lane 720 "${avenue[@]}" &
lane=$!
run trees 318 "${avenue[@]}"
run last_trees 402 --load "$tmp/trees.castle" --timber-stats
wait "$lane"
cmp "$tmp/lane.castle" "$tmp/last_trees.castle"
awk '
    /^request: 0 / {first=$31}
    /^request: 318 / {part=$31}
    /^request: 720 / {last=$31}
    /^logs:/ && $8<1212 && $8>1130 && $9>1036 && $9<1046 {
        if ($13!="FALSE" || $18!="GRASS" || ($9>1039.6 && $9<1042.4)) bad++
        stacks[$8,$9]=1
        if (!$16) passable=1
    }
    # The opening crew sometimes cuts one roadside tree before
    # the order. Every tree they fell after it needs a distinct stand.
    END {if (bad || !passable || first>=part || part>=last || last-first<5 || length(stacks)!=last-first) exit 1
         print last-first, "trees came down beside the long road."}
' "$tmp/lane.log"
echo "All lanes opened and the mid-cut save matched."
rm -rf "$tmp"
