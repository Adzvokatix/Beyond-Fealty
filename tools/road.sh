#!/bin/bash
# A road (John, 2026-12-09: "We're going to add a road that's 2 meters wide to connect the square to
# faraway stockpiles"; his pages of that day: "ROAD 2m"; Castle.Colony.Lay_Road, the Road tool, the
# scripts' --road and --later H road X0 Y0 X1 Y1: two paths laid side by side along a middle line), and a
# cart keeping to it (Castle.Colony.Set_Cart_Roads, on by default; --no-cart-roads: a cart's own way
# chosen by its length alone, as before).
#
# Squarely: the tests' colony on its square (1238 1058) with a stockpile, the stockyard, housing and a
# stable, a road ordered on the third morning from the end of the stockyard's own path 98 m west, and a
# second stockpile put down beside its far end an hour later. Once the storehouse is working, close
# the near pile 20 days after the start (hour 480). A day later designate the distant pile
# for timber and ask for 80 logs in reserve. Run for 41 days. It fails unless
#   the road is planned as two paths, three thousand blocks of them or more, its far end reached;
#   none of any path is left to lay at the end (the band laid it), and two paths lie side by side along
#     250 m or more of the stretches there are (colony_run --width-stats: the road's two lanes, each 2 m
#     of path across, and the zones' own paths beside the square's);
#   a stockhand took a cart out three times or more, a way of a cart's own was found for every leg and
#     no cart was turned about where it stood, thirteen live and nobody is said to be starving;
#   with and without road preference, the near pile is cleared and a cart actually brings freight
#     from the far pile to the stockyard and finishes unloading there, including timber;
#   a cart in tow had its middle on a path's own ground for four fifths of its time or more, and for a
#     smaller share of it with --no-cart-roads (the count must go on seeing what the rule is for).
# At 45 degrees: the tests' colony on the square at 840 840 with a road ordered on the third morning from
# the middle of its free side, 28 m north-west; eight days.  It fails unless the road is laid whole (none
# of any path left to lay), 50 m or more of stretches have two paths side by side, and no block column
# between two paths or beside a zone is earth still to lay (the row of blocks between two slanting
# strips is the path's to lay); and unless, with one lane ordered taken away on the sixth morning, both
# lanes go (four stretches) and no stretch of path is left with another beside it but the zones' own.
# Then the squarely layout saved on its fourth day, the road half laid, loaded and run on to the eighth:
# the straight run's state.
# (Both layouts are on the square of eleven metres, --square-11, which they were laid out round; the
# square of fifteen with a road to a far stockpile is the game as it is played: tools/today_check.sh.
# And with their stockpiles stepped, --no-pile-flat: the squarely one is laid out round his hillside
# stockpile, which made one level is cut sixteen blocks, and the road ordered past it then stops at the
# lord's cart, the far stockpile refused (the one-level rule, on by default since 2026-12-11, is
# tools/pile_flat.sh's).)
# **The hour the squarely road is ordered at is found by the script** (since the afternoon of 2026-12-12).
# Its line begins where the lord's cart stands until the carts are drawn into the stable, and a road is not
# planned through a cart ("the road stops at ..., short of ...: the lord's cart ahead"): ordered at hour 54,
# as this was written, it was planned whole while the carts were drawn in before that hour, and stopped at
# its first metre once a rule moved the game's course by an hour (the one-level stockpile, above; and the
# path before a door cut to one row, Set_Stair_Landing: the carts are drawn in between hours 54 and 55).
# So the layout is run three and a half days with the road ordered at hour 54, 60, 66 and 72, and the first
# hour at which it is planned whole is the hour of every run below; it fails if none is.
#   tools/road.sh                 (about a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square-11 --no-pile-flat"
SQUARELY="--square 1238 1058 0 --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 --housing-pull 1250 1058 1284 1058 2 --later 24 stable-box 1224.5 1058 2 --later 54 road 1228 1050 1130 1050 --later 55 stockpile-box 1140 1056 0"
SQUARELY_54=$SQUARELY
ROAD_H=
for h in 54 60 66 72; do
  ( try=$(echo "$SQUARELY_54" | sed "s/--later 54 road/--later $h road/; s/--later 55 stockpile-box/--later $((h + 1)) stockpile-box/")
    $BIN/colony_run $BAND $try $EXTRA --days 3.5 --log-hours 24 > "$TMP/try_$h.log" 2>&1 ) &
done
wait
for h in 54 60 66 72; do
  blocks=$(grep 'road planned:' "$TMP/try_$h.log" | head -n 1 | sed -E 's/.*road planned: ([0-9]+) blocks.*/\1/')
  if [ -z "$ROAD_H" ] && [ -n "$blocks" ] && [ "$blocks" -ge 3000 ] && ! grep -q 'the road stops at\|road refused' "$TMP/try_$h.log"; then
    ROAD_H=$h
  fi
done
if [ -z "$ROAD_H" ]; then
  echo "FAIL: squarely: the road is planned whole at none of hours 54, 60, 66 and 72 ($(grep -h 'the road stops at\|road refused' "$TMP"/try_*.log | head -n 1 | cut -c1-120))"
  ROAD_H=54
  touch "$TMP/failed"
fi
SQUARELY=$(echo "$SQUARELY_54" | sed "s/--later 54 road/--later $ROAD_H road/; s/--later 55 stockpile-box/--later $((ROAD_H + 1)) stockpile-box/")
ASLANT="--square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --later 24 stable-box 849.55 830.45 5 --later 54 road 835.5 844.5 815.5 864.5"
STATS="--log-hours 24 --who --width-stats --verge-stats --store-stats --box-stats"
two()   { grep '^path widths:' "$1" | tail -n 1 | sed -E 's/.* ([0-9.]+) m two side by side.*/\1/'; }
left()  { grep '^square at the end: its floor' "$1" | tail -n 1 | sed -E 's/.*; ([0-9]+) m of path still to lay.*/\1/'; }
alive() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
# With both piles open the three trips can all be to the near pile. Keep
# local food available until the storehouse opens. The eight-day restart
# still uses the original orders. Give the road a steady source of freight.
# A hunt may leave meat and hides here, but the herd can also move away.
# Keep the entire tow clock, including turns.
HAUL="$SQUARELY --later 480 remove-stockpile 2 --later 504 lumber-yard 1140 1056 --later 505 wood-reserve 80"
( $BIN/colony_run $BAND $HAUL $EXTRA --days 41 $STATS --cargo-stats > "$TMP/sq.log" 2>&1 ) &
sq=$!
( $BIN/colony_run $BAND $HAUL $EXTRA --no-cart-roads --days 41 $STATS --cargo-stats > "$TMP/sq0.log" 2>&1 ) &
sq0=$!
# (and with a horse backed into the shafts on the cart's own level, as before 2026-12-12, Set_Shafts_Ground: how
# many legs then have no way of a cart's own is said below and not held; it goes by where a cart happens to be
# set down, and was one of 42 when the fault was found here)
( $BIN/colony_run $BAND $HAUL $EXTRA --no-shafts-ground --days 41 $STATS > "$TMP/sqs.log" 2>&1 ) &
sqs=$!
( $BIN/colony_run $BAND $ASLANT $EXTRA --days 8 $STATS \
    --ground-map 819 839 845 859 --try-cart 835.25 844.75 19.5 826.25 853.75 21.25 > "$TMP/as.log" 2>&1 ) &
( $BIN/colony_run $BAND $ASLANT $EXTRA --later 126 remove-path 825.5 854.5 --days 8 $STATS > "$TMP/gone.log" 2>&1 ) &
( $BIN/colony_run $BAND ${ASLANT% --later 54 road*} $EXTRA --days 8 $STATS > "$TMP/none.log" 2>&1 ) &
( $BIN/colony_run $BAND $SQUARELY $EXTRA --days 8 --log-hours 24 > "$TMP/straight.log" 2>&1 ) &
( $BIN/colony_run $BAND $SQUARELY $EXTRA --days 4 --log-hours 24 --save "$TMP/half.castle" > "$TMP/save.log" 2>&1
  $BIN/colony_run --seed 1 --load "$TMP/half.castle" $EXTRA --days 4 --log-hours 24 > "$TMP/on.log" 2>&1 ) &
haul_ok=1
for pid in "$sq" "$sq0" "$sqs"; do wait "$pid" || haul_ok=0; done
wait

# squarely
# Project the handler's local coordinates back to the cart centre.
# Match the load and unit counts on the same cart at the two frontages,
# then wait for the last load to leave the handler's hands at staging.
far_loads() {
  awk '
    /^later, .*stockpile put down: [1-9]/ { pile=1 }
    /^stockman,/ { store=1 }
    /^later, .*stockpile 2 is to go:/ { moved=pile && store }
    /^after .*a stockpile ordered removed is gone/ { cleared=moved }
    /^later, .*lumber yard designated: stockpile [1-9]/ { yard=moved }
    /^later, .*wood reserve 80$/ { reserve=yard }
    /^cargo:/ && moved {
        k=$4
        if (leg[k]!=$5 || tick[k]+1!=$2) {
            x=$16 - $8*cos($20) + $9*sin($20)
            y=$17 - $8*sin($20) - $9*cos($20)
            back[k]=($5=="UNLOAD_CART" && x>=1228 && x<=1248 && y>=1050 && y<=1051 &&
                     far[k] && $11==loads[k] && $22==units[k] && $22>0)
            far[k]=($5=="LOAD_CART" && x>=1139 && x<=1141 && y>=1050 && y<=1051 && !$11 && !$22)
            if ($5=="LOAD_CART") timber[k]=0
            leg[k]=$5
        }
        tick[k]=$2
        if ($5=="LOAD_CART") {
            loads[k]=$11
            units[k]=$22
            if (far[k] && reserve && $13=="WOOD" && $14>0) timber[k]=1
        } else if (back[k]) {
            if (timber[k]==1 && $13=="WOOD" && $14>0) timber[k]=2
            if (!$11 && !$22 && !$14) {
                delivered+=loads[k]
                if (timber[k]==2) wood_delivered=1
                back[k]=0
            }
        }
    }
    /^state:/ { finished=1 }
    END { if (!finished || !cleared || !delivered || !wood_delivered) exit 1; print delivered }
  ' "$1"
}
road_clock() {
  sed -nE 's/^carts on paths: .*in tow for ([0-9]+) s, .*own ground for ([0-9]+) s of them.*/\1 \2/p' "$1"
}
L="$TMP/sq.log"; O="$TMP/sq0.log"
far=$(far_loads "$L") || far=0
far0=$(far_loads "$O") || far0=0
planned=$(grep 'road planned:' "$L" | head -n 1 | sed -E 's/.*road planned: ([0-9]+) blocks.*/\1/')
short=$(grep -c 'the road stops at\|road refused' "$L")
trips=$(grep '^staging:' "$L" | tail -n 1 | sed -E 's/.*and on ([0-9]+) trips with a cart.*/\1/')
noway=$(grep '^carts in tow:' "$L" | tail -n 1 | sed -E 's/.*none found ([0-9]+) times.*/\1/')
spot=$(grep '^carts in tow:' "$L" | tail -n 1 | sed -E 's/.*turned about where they stood ([0-9]+) times.*/\1/')
clock=$(road_clock "$L") || haul_ok=0
clock0=$(road_clock "$O") || haul_ok=0
read -r tow on <<< "$clock"
read -r tow0 on0 <<< "$clock0"
starving=$(awk '/starving|has died/ { n++ } END { print n+0 }' "$L" "$O") || haul_ok=0
said="squarely, 41 days: the road, ordered at hour $ROAD_H, planned as ${planned:-?} blocks of two paths (stopped short or refused: $short); $(left "$L") m of any path left to lay; two paths side by side along $(two "$L") m; ${trips:-?} trips with a cart, no way of a cart's own ${noway:-?} times, turned about where it stood ${spot:-?} times; a cart in tow ${tow:-?} s, on a path's own ground ${on:-?} s of them; with --no-cart-roads ${on0:-?} of ${tow0:-?} s; $(alive "$L")"
noway_s=$(sed -nE 's/^carts in tow: .*none found ([0-9]+) times.*/\1/p' "$TMP/sqs.log") || haul_ok=0
said="$said; far loads delivered $far, with --no-cart-roads $far0; with --no-shafts-ground no way of a cart's own ${noway_s:-?} times (said, not held)"
if [ "$haul_ok" = 1 ] && [ "$far" -gt 0 ] && [ "$far0" -gt 0 ] && [ "$(alive "$O")" = "13 living" ] && [ -n "$noway_s" ] \
   && [ "${planned:-0}" -ge 3000 ] && [ "$short" = 0 ] && [ "$(left "$L")" = 0 ] && [ "${trips:-0}" -ge 3 ] \
   && [ "$noway" = 0 ] && [ "$spot" = 0 ] && [ "$(alive "$L")" = "13 living" ] && [ "$starving" = 0 ] \
   && awk -v t="$(two "$L")" -v a="$on" -v b="$tow" -v c="$on0" -v d="$tow0" \
        'function valid(x, y) { return x ~ /^[0-9]+$/ && y ~ /^[0-9]+$/ && y > 0 && x <= y }
         BEGIN { exit !(t+0 >= 250.0 && valid(a,b) && valid(c,d) && a / b >= 0.8 && a / b > c / d) }'; then
  echo "$said"
else
  echo "FAIL: $said (lines of starving or dying: $starving)"
  touch "$TMP/failed"
fi

# at 45 degrees: laid whole, the row between the two strips with them; and taken away, both lanes
L="$TMP/as.log"; G="$TMP/gone.log"; N="$TMP/none.log"
python3 tools/zone_joins.py "$L" --road || touch "$TMP/failed"
planned=$(grep 'road planned:' "$L" | head -n 1 | sed -E 's/.*road planned: ([0-9]+) blocks.*/\1/')
verge=$(grep '^between the paths and the zones' "$L" | tail -n 1 | sed -E 's/.* ([0-9]+) earth still to lay.*/\1/')
removed=$(grep 'path removed:' "$G" | head -n 1 | sed -E 's/.*path removed: ([0-9]+) m, ([0-9]+) of ([0-9]+) stretches.*/\1 m, \2 stretches/')
starving=$(grep -c 'starving\|has died' "$L")
said="at 45 degrees, 8 days: the road planned as ${planned:-?} blocks; $(left "$L") m of any path left to lay; two paths side by side along $(two "$L") m ($(two "$N") m with no road ordered); ${verge:-?} block columns between two paths or beside a zone still to lay; $(alive "$L"); one lane ordered taken away on the sixth morning: ${removed:-nothing removed}, two paths side by side along $(two "$G") m after it"
if [ "${planned:-0}" -ge 700 ] && [ "$(left "$L")" = 0 ] && [ "$verge" = 0 ] && [ "$(alive "$L")" = "13 living" ] && [ "$starving" = 0 ] \
   && echo "$removed" | grep -q ', 4 stretches$' \
   && awk -v t="$(two "$L")" -v n="$(two "$N")" -v g="$(two "$G")" 'BEGIN { exit !(t >= n + 50.0 && g == n) }'; then
  echo "$said"
else
  echo "FAIL: $said (lines of starving or dying: $starving)"
  touch "$TMP/failed"
fi

if [ -n "$(grep '^state: ' "$TMP/straight.log")" ] && [ "$(grep '^state: ' "$TMP/on.log")" = "$(grep '^state: ' "$TMP/straight.log")" ]; then
  echo "the squarely layout saved on its fourth day, the road half laid, and run on to the eighth: the straight run's state"
else
  echo "FAIL: the squarely layout saved on its fourth day does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/on.log" | head -n 1 | cut -c1-100)"
  touch "$TMP/failed"
fi
[ -n "$KEEP" ] && cp "$TMP"/*.log "$KEEP"/ 2>/dev/null
[ -e "$TMP/failed" ] && { rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
exit 0
