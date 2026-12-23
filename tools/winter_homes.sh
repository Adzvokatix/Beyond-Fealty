#!/bin/bash
# A full first winter with actual building, no free supplies or finished houses.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Winter logs and saves kept in $tmp" >&2' ERR

start=(--world-deer --households --winter-store 10 --reserve meat 60 --square 1222 1050 0
       --stockyard-box 1222 1030.5 4)
yard=(--later 24 stable-box 1206.5 1050 2 --later 54 road 1212 1041 1130 1041
      --later 55 stockpile-box 1140 1035.5 4 --later 56 lumber-yard 1140 1035.5)
case "${1:-}" in
    compact)
        plan=(--housing-pull 1236 1050 1296 1050 2 --housing-pull 1222 1064 1222 1090 2 "${yard[@]}")
        lots=15 ;;
    scattered)
        plan=(--housing-pull 1236 1050 1270 1050 2 "${yard[@]}"
              --later 57 housing-pull 1134 1022 1134 1052 2
              --later 58 housing-pull 1270 1050 1305 1085 2)
        lots=12 ;;
    *) echo "Usage: $0 compact|scattered [fishing]" >&2; exit 2 ;;
esac
if [[ ${2:-} == fishing ]]; then
    start+=(--fishing-stats --later 0.1 fishing 1231 1004)
elif [[ -n ${2:-} ]]; then
    echo "Usage: $0 compact|scattered [fishing]" >&2
    exit 2
fi
run() {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" "$@" \
        --who --log-hours 24 --turn-stats --box-stats --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
run season 41 "${start[@]}" "${plan[@]}" &
season=$!
run autumn 20 "${start[@]}" "${plan[@]}"
run thaw 21 --load "$tmp/autumn.castle" --hearth-stats
wait "$season"
cmp "$tmp/season.castle" "$tmp/thaw.castle"
grep -Eq '^warm bed minutes: [1-9]' "$tmp/thaw.log"
grep '^warm bed minutes:' "$tmp/thaw.log"
if [[ ${2:-} == fishing ]]; then
    # Only the continuous trace sees every loan and every pair once.
    # In the compact plan the stable order arrives during preparation
    # of the first batch. Don't leave the pot raw until the third day.
    awk -v layout="$1" '
        /^food: day 21 0[.]0 h:/ { cooked=$21+0 }
        /^rod:/ && $6=="DELIVERING" { caught+=$14 }
        /^rod:/ && $6=="DROPPED" { dropped++ }
        /^fish supply:/ { accounted=$4+$6+$8+$10; in_pot=$10 }
        END {
            print caught+0, "fish brought home,", in_pot+0, "in the pot,", dropped+0, "dropped rods"
            if (layout=="compact" && !cooked) {
                print "No meal cooked by midnight on the day the stable was ordered"
                exit 1
            }
            exit (!in_pot || caught!=accounted)
        }
    ' "$tmp/season.log"
fi
grep '^state:' "$tmp/thaw.log"

awk -v layout="$1" -v lots="$lots" '
    /^food: day/ && $3>=45 && $3<=59 && $4=="0.0" {
        if ($6!=27 || $16!="cold" || $17!="0," || sample[$3]++) bad++
    }
    /^household:/ { household[$4]=$2; home[$4]=$9 }
    /^retinue:/ { water=$13 }
    /^drink:/ {
        if ($5!=household[$3] || $7<drinks[$3]) bad++
        if (!($3 in drinks)) at_load[$3]=$7
        drinks[$3]=$7
        cups+=$7
    }
    /^water:/ {
        # Count the opened pails only once. Held includes loads in flight.
        if ($3*12!=$5*12-$7+$9 || cups!=$9 || $7<0 || $11>27) bad++
        cups=0
        total=$9
    }
    /^provision:/ {
        # Before fields, the seed has no sink. A load may be in a hand
        # on its way from the square to the storehouse.
        if ($4!=0) bad++
        if ($2=="RATION_BREAD") {
            bread=$10
            if ($6+$8+bread!=720) bad++
        }
        if ($2=="SEED_GRAIN" && ($6+$8!=60 || $10!=0)) bad++
        if ($2=="VEGETABLE_SEED" && ($6+$8!=20 || $10!=0)) bad++
        kinds[$2]=1
    }
    /^beds:/ { beds=$2; straw=$7 }
    /^bed: house/ {
        if ($3!=home[$5] || $11!="TRUE" || !/route FOUND/ || /[1-9][0-9]* points of it in a wall/ || bed[$5]++) bad++
        if ($7<1150) distant++
    }
    END {
        for (i in home) {
            if (!(i in drinks) || drinks[i]<=at_load[i]) bad++
            h=home[i]
            f=household[i]
            if ((f in roof && roof[f]!=h) || (h && h in family && family[h]!=f)) bad++
            roof[f]=h
            if (h) family[h]=f
            if ((h!=0)!=(i in bed)) bad++
        }
        # A resident can have an old camp bed plus one inside.
        # A thin bed may take just one sheaf. A full bed takes two.
        if (length(sample)!=15 || length(home)!=27 || length(roof)!=15 || length(family)!=lots ||
            length(kinds)!=3 || beds!=27 || straw<27 || straw>2*(27+length(bed)) || water+0<=0 ||
            (layout=="scattered" && !distant)) bad++
        print layout, length(sample), "winter midnights,", length(family), "homes,", length(bed), "indoors,", straw, "bed sheaves,", water, "water,", total, "cups,", bread, "bread eaten,", bad+0, "errors"
        exit (bad!=0)
    }
' "$tmp/thaw.log"
rm -rf "$tmp"
