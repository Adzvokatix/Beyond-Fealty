#!/bin/bash
# On seed 1 the kit cart comes to rest south of the square, the stores
# cart on the eastern approach. Give orders after they have both stopped.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Cart clearance logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        "$@" --duty-stats --path-stats --log-hours 12 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}
town=(--square 1222 1050 0)
start=(--households "${town[@]}")
plots=(--later 1.7 stockyard-box 1222 1030.5 4 --later 1.716666666666667 stable-box 1237.5 1050 6)
run straight 216 "${start[@]}" "${plots[@]}" --caravan-stats &
straight=$!
run band 216 "${town[@]}" "${plots[@]}"
wait "$straight"
# A standing lead and a cart in hand must never claim the same horse.
awk '
    /^tether:/ {tied[$3, $7] = 1; if ($3 < 2040) before[$7] = 1}
    /^train cart:/ && $10 == "TRUE" && $4 > 2040 {
        moved[$6] = 1
        if (tied[$4, $6]) bad++
    }
    END {if (bad || !before[1] || !before[2] || !moved[1] || !moved[2]) exit 1}
' "$tmp/straight.log"
# The household caravan's five horses need the additional three stalls.
grep -q '^later, .*stable put down: 2000 block columns' "$tmp/band.log"
grep -q '^later, .*stable put down: 2480 block columns' "$tmp/straight.log"
for name in band straight; do
    grep -q '^later, .*stockyard put down: 400 places' "$tmp/$name.log"
    awk '
        /^horse gap:/ {
            if ($10<2.0 || $12<1.7) bad++
            samples++
        }
        /^handcart:/ {
            c=$5
            if ($7) {
                if (by[c] || $7==by[3-c]) bad++
                by[c]=$7
                salt[c]=$12
                bread[c]=$14
                grain[c]=$16
                seed[c]=$18
            } else {
                if (!by[c] || done[c]++ || $12!=salt[c] || $14!=bread[c] || $16!=grain[c] || $18!=seed[c]) bad++
                x[c]=$9
                y[c]=$10
            }
        }
        END {
            if (!samples || bad || !done[1] || !done[2] || (x[1]-x[2])^2+(y[1]-y[2])^2<6.76) exit 1
        }
    ' "$tmp/$name.log"
done
# Stop while both sets of shafts are in hand. Resume with the sowing
# stocks still aboard, then compare the whole colony and all land edits.
# Save on the observation itself. The first cart may be down one second later.
split=$(awk '/^handcart:/ && $7 {if (++n==2) {print $2; exit}}' "$tmp/straight.log")
run during "$split" "${start[@]}" "${plots[@]}"
# The switch only affects future orders. Existing moves must finish.
run resume "$((216-split))" --load "$tmp/during.castle" --no-cart-clearance
grep -q '^handcart: 0 s cart 1 by [1-9].* grain 60 seeds 20$' "$tmp/resume.log"
grep -q '^handcart: 0 s cart 2 by [1-9]' "$tmp/resume.log"
cmp "$tmp/straight.castle" "$tmp/resume.castle"
echo "Both bands cleared two plots. Both carts resumed in hand with the same final save."

# The same new order after loading a parked cart observes the chosen
# policy. Both runs begin with the same unclaimed stands.
run stopped 100 "${start[@]}"
order=(--load "$tmp/stopped.castle" --later 0.0333333333333333 stockyard-box 1222 1030.5 4)
run open 16 "${order[@]}" &
open=$!
run closed 16 "${order[@]}" --no-cart-clearance
wait "$open"
grep -q '^later, .*stockyard put down: 400 places' "$tmp/open.log"
grep -q '^handcart: .*cart 2 by [1-9]' "$tmp/open.log"
grep -q '^later, .*stockyard refused: the kit cart stands on it' "$tmp/closed.log"
if grep -q '^handcart:' "$tmp/closed.log"; then exit 1; fi
echo "Loading preserved the policy for new orders and completed existing moves."

# The cart deck must not masquerade as permanent construction. Inspect
# both lanes after the path crew has come through.
run road 1080 "${start[@]}" --later 1.7 road 1230 1050 1250 1050 &
road=$!
run slant 216 "${start[@]}" --later 1.7 stockyard-box 1222 1027 5
grep -q '^later, .*stockyard put down: 400 places' "$tmp/slant.log"
grep -q '^handcart: .*cart 2 by 0 ' "$tmp/slant.log"
run row 216 "${start[@]}" --later 1.7 housing-pull 1230 1054 1260 1054 2
grep -q '^later, .*2 rows zoned, room for [1-9]' "$tmp/row.log"
grep -q '^handcart: .*cart 1 by 0 ' "$tmp/row.log"
wait "$road"
grep -q '^later, .*road planned: 656 blocks' "$tmp/road.log"
test "$(grep -c '^path-stats at the end: stretch [56] .*328 columns in its width: 328 footpath, 0 to lay' "$tmp/road.log")" = 2
echo "The turned yard and the housing row were cleared. Both lanes are complete over the old cart bed."
# Remove the road before the shafts are taken, and again during the
# pull. A worker already moving the cart sets it down off the old line.
# A worker can now be unloading the rack when the order arrives.
# Schedule cancellation from the actual pull in the uninterrupted run.
pull_time() {
    awk -v until="$2" '
        /^handcart: .*cart 1 by [1-9]/ {if(!up) up=$2}
        /^handcart: .*cart 1 by 0 / && up && !down {down=$2}
        END {
            if(up<=103 || down<=up+1) exit 1
            printf "%.10f", (until=="before" ? 102+up : up+down)/120
        }
    ' "$tmp/$1.log"
}
line=(--later 1.7 road 1230 1050 1250 1050)
run stop 216 "${start[@]}" "${line[@]}" --later "$(pull_time road before)" remove-path 1237 1049.5 &
stop=$!
run finish 216 "${start[@]}" "${line[@]}" --later "$(pull_time road during)" remove-path 1237 1049.5
wait "$stop"
for name in stop finish; do
    grep -q '^later, .*path removed: 40 m, 2 of 6 stretches' "$tmp/$name.log"
done
if grep -q '^handcart:' "$tmp/stop.log"; then exit 1; fi
grep -q "^the arrival: .*lord's cart .* at1233.00,1050.00" "$tmp/stop.log"
awk '
    /^handcart: .*cart 1 by [1-9]/ {up=1}
    /^later, .*path removed/ && up {removed=1}
    /^handcart: .*cart 1 by 0 / && removed && $16==60 && $18==20 {down=1}
    END {exit !down}
' "$tmp/finish.log"
# Put a street through the recorded destination while both carts move.
# Prove the street actually takes that stand before checking the detour.
run divert 216 "${start[@]}" "${plots[@]}" --later "$(pull_time straight during)" road 1236 1043 1253 1043 &
divert=$!
run pile 216 "${start[@]}" --later 1.7 stockpile-box 1222 1032.5 4
grep -q '^later, .*stockpile put down: 87 places.*0 parts left out' "$tmp/pile.log"
grep -q '^handcart: .*cart 2 by 0 ' "$tmp/pile.log"
wait "$divert"
awk '
    NR==FNR {
        if (/^handcart: .*cart 1 by 0 / && $9>=1236 && $9<=1253 && $10==1043) blocked=1
        next
    }
    /^handcart: .*cart 1 by [1-9]/ {up++}
    /^later, .*road planned:/ && up {new=1}
    /^handcart: .*cart 1 by 0 / && new && ($9<1234 || $9>1255 || $10<1041 || $10>1045) {down++}
    END {if (!blocked || up!=1 || down!=1) exit 1}
' "$tmp/straight.log" "$tmp/divert.log"
echo "A cancelled order released the parked cart. A pull underway finished safely after cancellation or a change of plan."

# After the first night a bush blocks the near wheel along the eastern
# approach. The pull needs a stand beyond the old twenty-metre search.
# Save between parking and tying the horse to the cart again.
run night 1080 "${start[@]}"
south=(--load "$tmp/night.castle" --later 5.1 stockyard-box 1222 1030.5 4 --tent-stats)
run across 450 "${south[@]}" &
across=$!
run walking 345 "${south[@]}"
run hitched 105 --load "$tmp/walking.castle" --tent-stats
wait "$across"
grep -q '^later, .*stockyard put down: 400 places' "$tmp/across.log"
awk '
    /^handcart:/ && $5==2 {
        if ($7) up++
        else if (up && ($9-1222)^2+($10-1038)^2>400) down++
    }
    /^horse gap:/ && ($10<2.0 || $12<1.7) {bad++}
    END {exit (bad || up!=1 || down!=1)}
' "$tmp/across.log"
awk '
    /^camp horses:/ {
        if ($7!=0 || $11<0.049 || $11>0.0502) bad++
        if (NR==FNR && $3==4) loose++
        if (NR!=FNR && $3==5) tied++
    }
    END {exit (bad || loose!=1 || tied!=1)}
' "$tmp/walking.log" "$tmp/hitched.log"
cmp "$tmp/across.castle" "$tmp/hitched.castle"
echo "The cart cleared the south yard. The horse finished its walk back to a post after reload."
rm -rf "$tmp"
