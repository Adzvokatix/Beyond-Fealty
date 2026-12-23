#!/bin/bash
# A door's drop on its landing (a fault found on 2026-12-11; Castle.Colony.Set_Drop_Floor, --no-drop-floor).
# Where loads are put down before a hovel's door was the walking map's highest floor there; a log of the hovel's
# frame in the next block column, in the same half metre, has a floor on it three metres up, and neither the
# cart's unloading nor the stockman's carry found a way to it: the load went back to the staging, and the
# builder waited for the cart that kept coming.  Now, where there is more than one floor there, the one nearest
# the landing's level.  (tools/colony_check holds the case alone: a log put over the next column of a hovel's drop.)
#
# The seed 1 opening (tools/today_run.sh) with a second line of housing pulled east of the square, up
# the hillside, run on fourteen and a half days from the pull (30 days for a line pulled at hour 372, as it was
# written; a line pulled later has as long to be built).  **Which late line meets the fault is found here, not
# written here**: the log in a
# drop's half metre is the lintel over the door (two metres up: the door is eight blocks high), in the front
# wall's row of block columns, which shares a half metre with the drop's row on one parity of the wall against
# the half-metre grid only, and holds a floor only while the frame stands without its walls over it; so it
# rests on the day the cart comes, and every rule that moves the game's course moved it (the line was pulled at
# hour 408 when written; at 372 once the far stockpile kept a strip for its walls, 2026-12-12, where of twelve
# hours two met it; and at none of those two once nobody stood in the air, the same day; and at none of those
# twelve once a stockpile's walls were stepped, that evening: of twenty-four hours four meet it, 312, 336, 516
# and 576).  So:
# 0. the line pulled at each of twenty-four hours, from the thirteenth day to the twenty-fourth, with --no-drop-floor:
#    it fails unless at one of them at least some unloading or carry found no way to a hovel's drop (the count
#    must go on seeing what the rule is for).  The first of them is the late line of parts 1 and 2.
# 1. that line with the rule: it fails unless no cart's unloading and no stockman's carry found no way to a
#    hovel's drop, loads were put down at a hovel's door, every hovel stands at the end and thirteen live.
# 2. saved two hours before the cart first comes to that line (found from the run's own log), and loaded: the
#    loads are put down at a hovel's door, none finds no way, and every hovel stands at the end.  (Not
#    compared with the straight run's state: in this layout a save taken while the late line's hovels are being
#    built parts from the straight run with or without the rule, and on main's gated build too:
#    docs/production/State.md, "Found and not mended".)
# 3. current rules at hours 300 and 432. Both must show real door and parking work in three weeks,
#    and every house must stand by then at 432. Continue the earlier order through the last roof.
# If part 0 fails, look first whether the fault can still be met at all (tools/colony_check holds the rule
# alone, on a made-up hovel), then try other hours.
# Nothing here measures what it does to the building: only that the load reaches the door.
#   tools/door_drop.sh       (exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
FAIL=0
HOURS="300 312 324 336 348 360 372 384 396 408 420 432 444 456 468 480 492 504 516 528 540 552 564 576"
STATS="--store-stats --log-hours 24"
pull() { echo "--later $1 housing-pull 1270 1050 1304 1050 2"; }
days() { echo "$1 / 24 + 14.5" | bc -l; }       # (how long a game with its line pulled at that hour is run)

# Recreate the building order that put the lintel on the drop. Keep
# the same kitchen, felling, levelling and walking timetable for both sides and reloads.
# Match the flat stable and original cart route as well. A newer
# approach can put a cart at a different doorway before day twenty.
run() {
  local name=$1
  shift
  ( "$@" --no-night-rack --no-path-bends --no-timber-clearance --earth-loads \
      --no-pastures --no-work-crews --no-wall-joins --no-pen-banks --no-cart-tracks --no-whole-bushes > "$TMP/$name.log" 2>&1 || echo "exit $?" >> "$TMP/$name.log" ) &
}
broken() { grep -c '^exit \|raised \|load failed' "$1"; }
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
no_way() { grep '^deliveries:' "$1" | tail -n 1 | sed -n -E "s/.*no way found to a hovel.s drop: *([0-9]+) times.*/\1/p"; }
put() { grep '^deliveries:' "$1" | tail -n 1 | sed -n -E 's/.* ([0-9]+) loads put down at a hovel.s door.*/\1/p'; }
housing() { grep '^housing:' "$1" | tail -n 1; }
standing() { housing "$1" | sed -n -E 's/^housing: ([0-9]+) standing, ([0-9]+) being built.*/\1 \2/p'; }

# ---- 0. the late line at twenty-four hours with the rule off: which of them meets the fault
# All 24 orders begin after the first twelve days. Share the lead-in
# within each group of eight. These controls use the old landing rule
# from the start, including the first housing row. The on, save and
# load comparisons below still start independently of these controls.
for d in 12 16 20; do
  run morning_$d env BIN=$BIN tools/today_run.sh "$d" $STATS --no-drop-floor --save "$TMP/day$d.castle"
done
wait
for d in 12 16 20; do
  if [ ! -s "$TMP/day$d.castle" ] || [ "$(no_way "$TMP/morning_$d.log")" != 0 ]; then
    echo "FAIL: missing day $d checkpoint or an earlier missed drop"
    exit 1
  fi
done

# Limit fan-out even when the release and debug tests run together.
# Each process also has its own map workers.
active=0
for h in $HOURS; do
  if ((active == 4)); then
    wait -n
    active=$((active-1))
  fi
  d=$((12 + (h-300)/96*4))
  later=$((h-d*24))
  run off_$h "$BIN/colony_run" --seed 1 --load "$TMP/day$d.castle" --days "$(days "$later")" \
      $(pull "$later") $STATS --no-drop-floor
  active=$((active+1))
done
wait
H=; met=; off_broken=0
for h in $HOURS; do
  off_broken=$((off_broken + $(broken "$TMP/off_$h.log")))
  n=$(no_way "$TMP/off_$h.log")
  if [ -z "$n" ] || ! grep -q '^state:' "$TMP/off_$h.log"; then
    echo "FAIL: incomplete control at hour $h"
    exit 1
  fi
  if [ "$n" -ge 1 ]; then met="$met $h"; [ -z "$H" ] && H=$h; fi
done
if [ -z "$H" ] || [ "$off_broken" != 0 ]; then
  echo "FAIL: a late line up the hillside pulled at each of the hours $HOURS, with --no-drop-floor: at none of them did an unloading or a carry find no way to a hovel's drop ($off_broken runs broken): the rule's off half shows nothing; look whether the fault can still be met (tools/colony_check holds the rule alone), then try other hours"
  exit 1
fi
off_n=$(no_way "$TMP/off_$H.log"); off_h=$(housing "$TMP/off_$H.log" | sed -n -E 's/.*(a hovel: [^;]*).*/\1/p')

# ---- 1. that late line with the rule (everyone's doing each half hour: when the cart comes to it)
END=$(days $H)
run on env BIN=$BIN tools/today_run.sh $END $(pull $H) --store-stats --log-hours 0.5
wait
on_n=$(no_way "$TMP/on.log"); put_n=$(put "$TMP/on.log"); on_h=$(standing "$TMP/on.log")
if [ "$(broken "$TMP/on.log")" = 0 ] && [ "$on_n" = 0 ] && [ "${put_n:-0}" -ge 1 ] && [ "$on_h" = "13 0" ] \
   && [ "$(living "$TMP/on.log")" = "13 living" ]; then
  echo "a late line up the hillside, pulled at hour $H (of the hours $HOURS the rule off meets the fault at:$met), $(printf '%.1f' $END) days: no unloading or carry found no way to a hovel's drop ($put_n loads put down at a hovel's door), every hovel stands, 13 living; with --no-drop-floor $off_n found none (${off_h:-every hovel stands})"
else
  echo "FAIL: a late line up the hillside, pulled at hour $H, $(printf '%.1f' $END) days: no way to a hovel's drop ${on_n:-?} times (0), ${put_n:-?} loads put down at a hovel's door (1 at the least), standing and being built '${on_h:-?}' (13 0), $(living "$TMP/on.log"); with --no-drop-floor ${off_n:-?} times; $(broken "$TMP/on.log") runs broken"
  FAIL=1
fi

# ---- 2. saved two hours before the cart first comes to that line, and loaded
# (the first half hour after the pull at which somebody leads the kit cart to a hovel being built: days from the
# run's start, which is day 20 at seven; two hours less; a half hour is a rebuild, so the save is on one)
AT=$(awk -v h="$H" '/^food: day/ { d = $3; t = $4 }
     /who:.*with the kit cart to a hovel being built/ { at = (d - 20) + (t - 7) / 24; if (at * 24 > h) { printf "%.10f", at - 2 / 24; exit } }' "$TMP/on.log")
if [ -z "$AT" ]; then
  echo "FAIL: saved before the cart comes to that line: in $(printf '%.1f' $END) days nobody led the kit cart to a hovel being built after hour $H"
  exit 1
fi
run saved env BIN=$BIN tools/today_run.sh $AT $(pull $H) $STATS --save "$TMP/before_the_cart.castle"
wait
run loaded $BIN/colony_run --seed 1 --load "$TMP/before_the_cart.castle" --days "$(echo "$END - $AT" | bc -l)" $STATS
wait
l_n=$(no_way "$TMP/loaded.log"); l_put=$(put "$TMP/loaded.log"); l_h=$(standing "$TMP/loaded.log")
if [ "$(broken "$TMP/saved.log")" = 0 ] && [ "$(broken "$TMP/loaded.log")" = 0 ] && [ "$l_n" = 0 ] \
   && [ "${l_put:-0}" -ge 1 ] && [ "$l_h" = "13 0" ]; then
  echo "saved after $(printf '%.2f' $AT) days, two hours before the cart first comes to that line, and loaded: $l_put loads put down at a hovel's door, none found no way, every hovel stands at the end"
else
  echo "FAIL: saved after $AT days, two hours before the cart first comes to that line, and loaded: no way to a hovel's drop ${l_n:-?} times (0), ${l_put:-?} loads put down (1 at the least), standing and being built '${l_h:-?}' (13 0); $(broken "$TMP/saved.log") and $(broken "$TMP/loaded.log") runs broken"
  FAIL=1
fi
# Two live orders which also caught the old lintel. At hour 300 the
# crews are still building the storehouse and the fourth hovel. At
# hour 432 the storehouse stands. Give both three weeks to deliver and
# keep the three-week completion test on the established settlement.
clear_routes() {
  grep -q '^carts in tow: .*none found 0 times; turned about where they stood 0 times' "$1" &&
    [[ $(no_way "$1") == 0 && $(living "$1") == "13 living" ]]
}
for h in 300 432; do
  LIVE_END=$(echo "$h / 24 + 21" | bc -l)
  log="$TMP/live_$h.log"
  if ! env BIN="$BIN" tools/today_run.sh "$LIVE_END" $(pull "$h") $STATS --save "$TMP/live_$h.castle" >"$log" 2>&1 ||
     ! grep -Eq '^door handoffs: [1-9][0-9]* carts parked' "$log" ||
     ! clear_routes "$log" || [[ $(put "$log") -lt 1 ]] ||
     ! awk -v h="$h" '/^housing:/ {ok=($2+$4==13 && $2 >= (h==300 ? 11 : 13))} END {exit !ok}' "$log"; then
    echo "FAIL: live hillside at hour $h"
    grep -E '^door handoffs:|^carts in tow:|^deliveries:' "$log"
    tail -10 "$log"
    FAIL=1
  else
    echo "Current opening, hour $h: $(put "$log") loads, $(standing "$log" | cut -d' ' -f1) hovels and no missed routes or drops. $(grep '^door handoffs:' "$log")"
  fi
done
# At the first checkpoint the crew was walling number twelve. Verify
# that both remaining houses finish and no journey fails on reload.
log="$TMP/finished.log"
if ! "$BIN/colony_run" --seed 1 --load "$TMP/live_300.castle" --days 4 $STATS >"$log" 2>&1 ||
   ! clear_routes "$log" || [[ $(standing "$log") != "13 0" ]]; then
  echo "FAIL: incomplete hillside or missed delivery after resuming the hour-300 order"
  tail -10 "$log"
  FAIL=1
else
  echo "Current opening, hour 300: all 13 houses stand four days later, 13 living."
fi
exit $FAIL
