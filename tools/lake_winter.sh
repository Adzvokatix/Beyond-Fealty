#!/bin/bash
# Long seasonal replay. The huts, their fittings and the stockyard are
# all built by the village from the ordinary household opening.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Lake logs and saves kept in $tmp" >&2' ERR

plan=(--world-deer --households --square 1786 820 0 --winter-store 10 --reserve meat 60
      --later 0.05 fisher-hut 1802 798 0 --later 0.2 fisher-hut 1811 800 7
      --later 168.05 stockyard-box 1786 837 0 --later 168.1 housing-pull 1753 808 1775 830 2
      --later 168.15 craft-quarter 1760 823 --later 168.16 craft-quarter 1768 815)

run() {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" --who \
        --log-hours 24 --fishing-stats --hearth-stats "$@" --save "$tmp/$name.castle" \
        > "$tmp/$name.log" 2>&1 || { tail -8 "$tmp/$name.log"; return 1; }
}

# Run to the first spring morning twice. Then play three more days
# with a restart while both fishing places are still frozen.
run winter 41 "${plan[@]}" &
winter=$!
run autumn 20 "${plan[@]}"
run resumed 21 --load "$tmp/autumn.castle"
wait "$winter"
cmp "$tmp/winter.castle" "$tmp/resumed.castle"
run spring 3 --load "$tmp/winter.castle"
run ice 1.25 --load "$tmp/resumed.castle"
run thaw 1.75 --load "$tmp/ice.castle"
cmp "$tmp/spring.castle" "$tmp/thaw.castle"

# Both sides of this street meet the old diagonal. Before the pull the
# village has no unstarted plots. Each place reported by the order must
# still be either open or under construction a second later.
run street 0.0007 --load "$tmp/autumn.castle" --later 0 housing-pull 1762 834 1762 898 2
grep -q '^housing: .*0 being built, .*room for 0 more' "$tmp/street.log"
grep -q '^later, .*2 rows zoned, room for 15 hovels, joined to housing' "$tmp/street.log"
grep -q '^housing: .*4 being built, .*room for 11 more' "$tmp/street.log"

# The two continuous traces meet at the same frozen morning. A
# landing adds five fish. Count hook additions separately from removals
# and account for every fish still outside the kitchen at the end.
awk '
    function fail(reason) {
        print FILENAME, FNR, reason, $0 > "/dev/stderr"
        bad++
    }
    FNR==1 {spring=(NR!=1)}
    /^food: day/ {
        if ($6!=27) fail("lost a resident")
        if (!spring && $3>=45 && $3<=59 && $4=="0.0") {
            if ($16!="cold" || $17!="0," || midnight[$3]++) fail("winter midnight")
        }
    }
    /^provision: RATION_BREAD/ {
        if ($4+$6+$8+$10!=720) fail("bread balance")
        if (!spring) bread=$10
    }
    /^float: tick/ && $4=="lake" {
        z=$5
        if ($6=="frozen") frozen[z]=1
        else if ($6=="open" && frozen[z]) {
            if (spring) thawed[z]=$3
            frozen[z]=0
        }
    }
    /^rod:/ && $13=="lake" {
        z=$14
        if ($6=="TO_RACK" || $6=="CASTING") {
            if (frozen[z] || (spring && (!thawed[z] || $3<=thawed[z]))) fail("fishing through ice")
        }
        if ($6=="LANDING") {
            caught+=5
            if (spring) returned[z]++
        }
    }
    /^lake rail:/ {
        h=$6
        if ($8<0 || $8>5) fail("rack capacity")
        if ($8>prev[h]) hung+=$8-prev[h]
        prev[h]=$8
    }
    /^lake post:/ {
        h=$4
        if ($6!="FALSE" || !$8 || $10!="AS_FISHER" || $12!=h || $14!=$8 || $16!="TRUE")
            fail("worker lost post or bed")
        if (!spring) worker[h]=$8
        else if (worker[h]!=$8) fail("post changed hands")
        else seen[h]++
    }
    /^fish supply:/ {
        moved=$4+$6+$8+$10
        cooked=$10
        if (!spring) winter_pot=cooked
    }
    /^lake hooks:/ { hooks[$4]=$6 }
    END {
        for (h in hooks) left+=hooks[h]
        print length(midnight), "winter midnights,", bread, "bread eaten by spring,", winter_pot, "fish cooked"
        print caught, "landed by day three,", hung, "hung,", left+0, "on hooks,", moved, "collected,", cooked, "cooked"
        if (bad || length(midnight)!=15 || !bread || !winter_pot || cooked<=winter_pot ||
            length(seen)!=2 || length(returned)!=2 || length(hooks)!=2 || length(thawed)!=2 ||
            caught!=hung || hung!=moved+left) exit 1
    }
' "$tmp/winter.log" "$tmp/spring.log"
grep '^state:' "$tmp/spring.log"
echo 'PASS both lake workers resumed without new orders and both restarts matched'
# Branch from the same paid, staffed village with the porters reassigned.
tools/winter_portage.sh "$tmp/autumn.castle"
rm -rf "$tmp"
