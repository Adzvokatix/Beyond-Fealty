#!/bin/bash
# The square of fifteen metres and its corners, the colony's first store (John, 2026-12-09: "The square is
# going to be extended by 2 meters on on each on each side, and the corners of the square are going to be
# used as the intermediate storage at the beginning of the game for storing, straw and initial pile of wood
# and food, stuff like that, at the square until the stockyard is built ... once the stockyard's built,
# everything's moved to the stockyard"; his page of that day: "CORNERS INITIAL STORAGE";
# Castle.Colony.Set_Square_Fifteen, --square-11; Set_Corner_Store, --no-corner-store).
#
# Squarely: the game as it is played (tools/today_run.sh: no stockpile put down until the third morning's,
# 108 m off), 41 days.  It fails unless
#   the square is founded with 3,600 block columns of floor and sixty places in its corners;
#   nine hours before that first stockpile is put down (2.25 days) the corners hold something on ten
#     places or more, the cook has put meat from those corners into the pot, and nobody has
#     stood with a load and nowhere to put it;
#   with --no-corner-store, by then, somebody has (the count must go on seeing what the rule is for);
#   at the end the storehouse stands, the corners' places are closed, emptied and gone (none left), ten
#     loads or more were set out for off them once the storehouse stood, thirteen live and nobody is
#     said to be starving.
# At 45 degrees: the tests' colony on a square at 840 840 with the stockyard and a stable beside it and
# no stockpile at all, 17 days: 3,612 block columns of floor, fifty-five places or more (59: the middle of
# one is not the square's own ground, and it is not made), and the same of the end.  (This arm is where
# three of the band stood a week with earth in their hands, starving: Castle.Colony.Set_Floor_Load.  With
# historical baskets use EXTRA="--earth-loads --no-floor-load" to reproduce it.)
# Then the played game saved with the corners in use (2.5 days) and while they are being emptied (found
# from the first trip after the corners close). Both replays must reach the same state as the
# uninterrupted run, including the same world edits.
#   tools/corner_store.sh         (about a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
ASLANT="--square 840 840 1 --stockyard-box 853.3 853.3 7 --later 24 stable-box 850.96 829.04 5"
( tools/today_run.sh 41 --store-stats $EXTRA > "$TMP/sq.log" 2>&1 ) &
( tools/today_run.sh 2.25 --store-stats --hands-stats $EXTRA > "$TMP/early.log" 2>&1 ) &
( tools/today_run.sh 2.25 --store-stats $EXTRA --no-corner-meals > "$TMP/old_meals.log" 2>&1 ) &
( tools/today_run.sh 2.25 --store-stats $EXTRA --winter-store 0 > "$TMP/no_reserve.log" 2>&1 ) &
( tools/today_run.sh 2.25 --store-stats --no-corner-store $EXTRA > "$TMP/none.log" 2>&1 ) &
# With tool returns the last six loads cross after 07:00 on day 36.
( $BIN/colony_run $BAND $ASLANT $EXTRA --days 17 --log-hours 24 --who --box-stats --store-stats > "$TMP/as.log" 2>&1 ) &
end_days=18
remaining_days() { awk -v s="$1" -v d="$end_days" 'BEGIN { printf "%.12f", d - s / 1440 }'; }
( tools/today_run.sh "$end_days" $EXTRA --save-corner-move "$TMP/going.castle" --save "$TMP/straight.end" \
    > "$TMP/straight.log" 2>&1 ) &
( tools/today_run.sh 2.5 $EXTRA --save "$TMP/used.castle" > "$TMP/used_save.log" 2>&1
  "$BIN/colony_run" --seed 1 --load "$TMP/used.castle" $EXTRA --days "$(remaining_days 3600)" --log-hours 24 \
      --save "$TMP/used.end" > "$TMP/used_on.log" 2>&1 ) &
wait
alive()   { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
places()  { grep '^box at the start: zone 1,' "$1" | head -n 1 | sed -E 's/.*; ([0-9]+) places.*/\1/'; }
floor()   { grep 'the colony founded on a square' "$1" | head -n 1 | sed -E 's/.*; ([0-9]+) block columns of floor.*/\1/'; }
left()    { grep '^corner places:' "$1" | tail -n 1 | sed -E 's/^corner places: ([0-9]+) in .*/\1/'; }
gone()    { grep '^corner places:' "$1" | tail -n 1 | grep -o 'emptied and gone on day [0-9]* at [0-9.]* h'; }
moved()   { grep '^corner places:' "$1" | tail -n 1 | sed -E 's/.*; *([0-9]+) loads set out for off them.*/\1/'; }
nowhere() { grep '^stores: stood' "$1" | head -n 1 | sed -E 's/^stores: stood with a load and nowhere to put it ([0-9.]+) serf-hours.*/\1/'; }
stands()  { grep -c '^storehouse: on the stockyard, standing' "$1"; }
end_of() {   # NAME LOG FLOOR LEAST (the least places it may have: one whose middle is not the square's own ground is not made)
  local L=$2 starving
  starving=$(grep -c 'starving\|has died' "$L")
  local said="$1: founded with $(floor "$L") block columns of floor and $(places "$L") places in its corners; at the end $(left "$L") of them left ($(gone "$L")), $(moved "$L") loads set out for off them once the storehouse stood; the storehouse standing: $(stands "$L"); $(alive "$L")"
  if [ "$(floor "$L")" = "$3" ] && [ "$(places "$L")" -ge "$4" ] 2>/dev/null && [ "$(places "$L")" -le 60 ] && [ "$(left "$L")" = 0 ] && [ -n "$(gone "$L")" ] \
     && [ "$(moved "$L")" -ge 10 ] 2>/dev/null && [ "$(stands "$L")" -ge 1 ] && [ "$(alive "$L")" = "13 living" ] && [ "$starving" = 0 ]; then
    echo "$said"
  else
    echo "FAIL: $said (lines of starving or dying: $starving)"
    touch "$TMP/failed"
  fi
}
end_of "the game as it is played, 41 days" "$TMP/sq.log" 3600 60
end_of "at 45 degrees, 17 days, with no stockpile at all" "$TMP/as.log" 3612 55

# the first days: the corners in use, nobody with nowhere to put a load; and without them somebody has
# Before the first stockpile opens the corners are the only source of butchered meat.
# Count what reached the pot, so a cook who picks up a load and drops it again fails.
# A lift or tip can take less than a second. Follow the tick transitions.
if ! awk '/^kitchen:/ {
    if ($5 == "LIFT_FOOD" && $(NF-1) == "RED_MEAT") { cook=$4; amount=$NF; stage=1 }
    if ($4 != cook) next
    if ($5 == "STIR_POT" && stage == 3 && $NF == "LADLE") served=1
    if ($(NF-1) != "RED_MEAT" || $NF != amount) next
    if ($5 == "CARRY_FOOD" && stage == 1) stage=2
    if ($5 == "TIP_FOOD" && stage == 2) stage=3
  } END {exit !served}' "$TMP/early.log"; then
  echo "FAIL: expected the cook to lift, carry and tip the same meat, then stir"
  touch "$TMP/failed"
fi
for run in early no_reserve; do
  meat=$(grep '^meat in all stores:' "$TMP/$run.log")
  if grep -Eq ', [1-9][0-9]* put in the pot so far$' <<< "$meat" &&
     { [[ "$run" = early ]] || [[ "$meat" = *", 0 held for winter,"* ]]; }; then
    echo "$run, only the square open: $meat"
  else
    echo "FAIL: $run, expected corner meat to reach the pot: ${meat:-missing store report}"
    touch "$TMP/failed"
  fi
done
if ! awk '/^meat in all stores:/ {
    if (FILENAME == ARGV[1]) { old = $11; locked = ($5 == $7); seen_old++ }
    else { cooked = $11; free_meat = ($5 > $7); seen_new++ }
  }
  END {exit !(seen_old == 1 && seen_new == 1 && locked && free_meat && cooked + 0 > old + 0)}' \
  "$TMP/old_meals.log" "$TMP/early.log"; then
  echo "FAIL: the cook must get another portion while the winter order is active"
  touch "$TMP/failed"
fi
held=$(grep '^corner places hold:' "$TMP/early.log" | tail -n 1 | sed -E 's/^corner places hold: (.*); *([0-9]+) empty.*/\1/')
empty=$(grep '^corner places hold:' "$TMP/early.log" | tail -n 1 | sed -E 's/.*; *([0-9]+) empty.*/\1/')
said="after 2.25 days, before any stockpile is put down: $((60 - ${empty:-60})) of the sixty places in use (${held:-nothing}); stood with a load and nowhere to put it $(nowhere "$TMP/early.log") serf-hours; with --no-corner-store $(nowhere "$TMP/none.log")"
if [ "${empty:-60}" -le 50 ] && awk -v a="$(nowhere "$TMP/early.log")" -v b="$(nowhere "$TMP/none.log")" 'BEGIN { exit !(a == 0.0 && b >= 5.0) }'; then
  echo "$said"
else
  echo "FAIL: $said"
  touch "$TMP/failed"
fi

# saved with the corners in use, and while they are being emptied
want=$(grep '^state: ' "$TMP/straight.log")
if [ -n "$want" ] && [ "$(grep '^state: ' "$TMP/used_on.log")" = "$want" ] &&
    cmp -s "$TMP/straight.end" "$TMP/used.end"; then
  echo "Saved at 2.5 days with the road under way. The full save matches after $end_days days."
else
  echo "FAIL: saved after 2.5 days, it does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/used_on.log" | head -n 1 | cut -c1-100) for $want"
  touch "$TMP/failed"
fi
# Use the first half-hour boundary with a trip under way and goods left.
read -r at trips occupied < <(awk '/^corner move:/ {print $3, $5, $7; exit}' "$TMP/straight.log")
if [ ! -s "$TMP/going.castle" ] || (( trips < 1 || occupied < 1 || at <= 0 || at >= end_days * 1440 )); then
  echo "FAIL: no transfer observed before the end of the $end_days days"
  touch "$TMP/failed"
else
  left_days=$(remaining_days "$at")
  if "$BIN/colony_run" --seed 1 --load "$TMP/going.castle" $EXTRA --days "$left_days" --log-hours 24 \
        --save "$TMP/going.end" > "$TMP/going_on.log" 2>&1 &&
      [ -n "$want" ] && [ "$(grep '^state: ' "$TMP/going_on.log")" = "$want" ] &&
      cmp -s "$TMP/straight.end" "$TMP/going.end"; then
    echo "Saved at $at s after starting trip $trips with $occupied corner places occupied. The full save matches after $end_days days."
  else
    echo "FAIL: replay while clearing the corners from $at s differs at $end_days days. $(grep '^state: ' "$TMP/going_on.log") expected $want"
    touch "$TMP/failed"
  fi
fi
[ -n "$KEEP" ] && cp "$TMP"/*.log "$KEEP"/ 2>/dev/null
[ -e "$TMP/failed" ] && { rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
exit 0
