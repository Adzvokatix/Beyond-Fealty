#!/usr/bin/env bash
# Install the original rack at two storehouse doors, one with the
# working side reversed. Let the crew bring actual catches home.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Storehouse fishing logs and saves kept in $tmp" >&2' ERR

store() {
    local name=$1
    shift
    local bin="${BIN:-./bin}/colony_run" log="$tmp/$name.log"
    # Complete only the building here. The workers still have to
    # empty the kit cart, fold, move and assemble the rack.
    "$bin" --seed 1 --workers 2 --world-deer --households --square 1222 1050 0 \
        --stockyard-box "$@" --paths-built --time 23.5 --reserve straw 80 \
        --days 0.333333333333333 --yard-now --save "$tmp/$name.castle" >"$tmp/$name-yard.log" 2>&1
    "$bin" --seed 1 --workers 2 --load "$tmp/$name.castle" --days 1.708333333333333 \
        --caravan-stats --fishing-stats --later 28.01 fishing 1231 1004 >"$log" 2>&1
    awk -v name="$name" '
        /^rack:/ && $4=="INSTALLED" {
            placed++
            x=$20; y=$21
            if ($14!="TRUE" || $16!=4) bad++
        }
        /^rod:/ && ($6=="TAKING" || $6=="PUTTING_BACK") {
            # Handedness changes the distance along the post. In
            # both views the worker must be on the open side.
            if (placed!=2 || $18!=16.25) bad++
            if (name=="west") {
                if (x!=1208.125 || $16<=x || $16>x+0.6 || $17<y+0.8 || $17>y+1.5) bad++
            } else if (y!=1036.125 || $17<=y || $17>y+0.6 || $16<x+0.8 || $16>x+1.5) bad++
            if ($6=="TAKING") taken[$5]++
            else back[$5]++
        }
        # A hunter due for bed can turn back without a bite. Count
        # only hooked catches, each of which must become a real load.
        /^rod:/ && $6=="LANDING" { hooked++ }
        /^rod:/ && $6=="DELIVERING" { delivered+=$14 }
        /^rod:/ && $6=="ON_RACK" { home++ }
        /^fish supply:/ { stored=$4; carried=$6; cart=$8; in_pot=$10 }
        END {
            for (k=1;k<=2;k++) if (!taken[k] || taken[k]!=back[k]) bad++
            if (!in_pot || delivered!=stored+carried+cart+in_pot || hooked*2!=delivered || home!=taken[1]+taken[2]) bad++
            print name, home, "round trips,", hooked, "catches,", stored+0, "in store,", carried+cart, "in transit,", in_pot+0, "in pot,", bad+0, "errors"
            exit (bad!=0)
        }
    ' "$log"
}

store west 1202.5 1050 2
store north 1222 1030.5 4
echo 'PASS two storehouse doors, both rods returned and all fish accounted for'
