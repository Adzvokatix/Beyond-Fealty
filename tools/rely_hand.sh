#!/bin/bash
# The stockyard the state change, its sixth piece: a load handed to the one who waits for it (his word of
# 2026-12-08: "yes they deliver everything that can be delivered"; Castle.Colony.Set_Rely_Fit,
# Set_Rely_Ladder, Set_Rely_Food, on by default; --no-rely-fit, --no-rely-ladder, --no-rely-food: the
# carpenter, a builder at its roof and the hungry take from the stockyard themselves, as before).
# It asks whether the thing works, not what it does to the band (his word of 2026-12-08).
#
# The carpenter's log and a roof's ladder: the played game with a second housing line pulled on its
# thirty-seventh morning (as tools/rely_out.sh), 30 days.  It fails unless, the storehouse standing, nobody
# but the stockman and the stockhands took from the stockyard a log for a fitting, a ladder for a roof or a
# log for a ladder; they handed the carpenter a log twice or more and a builder a ladder (or its log) once
# or more; a hovel of the second line stands (nine or more standing) and nobody died.  Unless, with
# --no-rely-fit --no-rely-ladder, the carpenter and a builder took them from the stockyard themselves and
# nothing was handed over.
# The log for a ladder: the played game with its housing pulled on the thirty-seventh morning and not at the
# founding (HOUSING_AT=408: no hovel's builder has left a ladder standing then, and the two made for the
# storehouse's roof are soon in use), 30 days.  It fails unless the stockman or a stockhand was carrying a
# log for a ladder to a builder at some three minutes, a builder was making a ladder after that, nobody but
# them took a log for a ladder or a ladder from the stockyard, a hovel stands and nobody died.
# Raw food: the played game with the cook given a gatherer's work on its thirty-eighth morning (420 h: in the
# game as it is played nobody eats raw food from the stockyard, there is stew), 24 days.  It fails unless
# nobody but the stockman and the stockhands took raw food from the stockyard to eat, they handed twenty
# shares or more to those who waited, nobody waited for food between ten at night and four in the
# morning, and nobody died.  Unless with --no-rely-food the band ate from the stockyard itself and nothing
# was handed over.  Unless, the two porters given gatherers' work as well at that hour (no stockman, no
# stockhand), the band eats from the stockyard itself again and nobody died: nothing is shut with nobody
# to bring it.  Unless with a third porter (two stockhands) both runs hold as the first did.
# Then the straight runs saved at the first three minutes at which their logs have the stockman or a
# stockhand fetching, and carrying, each of the three, and the carpenter, a builder and somebody hungry
# waiting, each loaded and run on to the end: the straight run's state.  It fails if a log has no such moment.
#   tools/rely_hand.sh        (about three minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
#   KEEP=dir  the runs' logs are copied there before they are cleared away
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END_A=30.0
END_B=24.0
LINE="--later 408 housing-pull 1284 1058 1318 1058 2"
NOCOOK="--later 420 job 13 Gatherer"
FAIL=0
tools/played_before.sh $END_A --store-stats --log-hours 0.05 $LINE $EXTRA > "$TMP/a.log" 2>&1 &
tools/played_before.sh $END_A --store-stats $LINE --no-rely-fit --no-rely-ladder $EXTRA > "$TMP/a_off.log" 2>&1 &
tools/played_before.sh $END_A --store-stats $LINE --gatherers 3 --porters 3 $EXTRA > "$TMP/a_two.log" 2>&1 &
HOUSING_AT=408 tools/played_before.sh $END_A --store-stats --log-hours 0.05 $EXTRA > "$TMP/c.log" 2>&1 &
tools/played_before.sh $END_B --store-stats --log-hours 0.05 $NOCOOK $EXTRA > "$TMP/b.log" 2>&1 &
tools/played_before.sh $END_B --store-stats $NOCOOK --no-rely-food $EXTRA > "$TMP/b_off.log" 2>&1 &
tools/played_before.sh $END_B --store-stats $NOCOOK --later 420 job 8 Gatherer --later 420 job 9 Gatherer $EXTRA > "$TMP/b_none.log" 2>&1 &
tools/played_before.sh $END_B --store-stats $NOCOOK --gatherers 3 --porters 3 $EXTRA > "$TMP/b_two.log" 2>&1 &
wait
# "the storehouse's fittings 12 / 6 / 4;" of the runner's line: from behind the staging, off it, off a stockpile
taken() { grep '^taken by the band' "$1" | tail -n 1 | grep -o "$2 [0-9]* / [0-9]* / [0-9]*" | sed -E "s/^$2 //; s| / | |g"; }
yard() { local a b c; read -r a b c <<< "$(taken "$1" "$2")"; echo $(( ${a:-0} + ${b:-0} )); }
handed() { grep '^handed over' "$1" | tail -n 1 | sed -nE "s/.*$2.*/\1/p"; }
standing() { grep '^housing:' "$1" | tail -n 1 | sed -E 's/^housing: ([0-9]+) standing.*/\1/'; }
died() { grep -c 'has died' "$1"; }
state() { grep '^state: ' "$1"; }

# the carpenter's log and a roof's ladder
line_a() {   # FILE: its counts as words
  echo "the band set out to take from the stockyard a log for a fitting $(yard "$1" "the storehouse's fittings") times, a ladder for a roof $(yard "$1" 'a ladder for a roof') and a log for a ladder $(yard "$1" 'a ladder'); the stockman and the stockhands handed the carpenter a log $(handed "$1" 'handed it one +([0-9]+);') times and a builder a ladder or its log $(handed "$1" 'handed a builder one +([0-9]+);'); $(standing "$1") hovels stand at the end, $(died "$1") dead"
}
ok_a() {     # FILE: the rules hold in it
  [ -n "$(state "$1")" ] && [ "$(yard "$1" "the storehouse's fittings")" = 0 ] && [ "$(yard "$1" 'a ladder for a roof')" = 0 ] \
    && [ "$(yard "$1" 'a ladder')" = 0 ] && [ "$(handed "$1" 'handed it one +([0-9]+);')" -ge 2 ] \
    && [ "$(handed "$1" 'handed a builder one +([0-9]+);')" -ge 1 ] && [ "$(standing "$1")" -ge 9 ] && [ "$(died "$1")" = 0 ]
}
said="a load handed over, $END_A days with a second housing line: $(line_a "$TMP/a.log")"
if ok_a "$TMP/a.log"; then echo "$said"; else echo "FAIL: $said"; FAIL=1; fi
said="with a third porter (two stockhands): $(line_a "$TMP/a_two.log")"
if ok_a "$TMP/a_two.log"; then echo "$said"; else echo "FAIL: $said"; FAIL=1; fi
said="with --no-rely-fit --no-rely-ladder $(line_a "$TMP/a_off.log")"
if [ "$(yard "$TMP/a_off.log" "the storehouse's fittings")" = 0 ] \
   || [ $(( $(yard "$TMP/a_off.log" 'a ladder for a roof') + $(yard "$TMP/a_off.log" 'a ladder') )) = 0 ] \
   || [ "$(handed "$TMP/a_off.log" 'handed it one +([0-9]+);')" != 0 ] \
   || [ "$(handed "$TMP/a_off.log" 'handed a builder one +([0-9]+);')" != 0 ]; then
  echo "FAIL: $said"; FAIL=1
else
  echo "$said"
fi

# the log for a ladder
log_at=$(awk '$1 == "who:" && /carrying a log for a ladder to a builder at a roof/ { print NR; exit }' "$TMP/c.log")
made_after=$(awk -v a="${log_at:-0}" 'a > 0 && NR > a && $1 == "who:" && /making a ladder/ { n++ } END { print n + 0 }' "$TMP/c.log")
said="the log for a ladder, $END_A days with the housing pulled on the thirty-seventh morning: the stockman or a stockhand was carrying a log for a ladder to a builder at $(grep -c 'carrying a log for a ladder to a builder at a roof' "$TMP/c.log") three minutes, a builder was making a ladder at $made_after after the first of them; the band set out to take from the stockyard a ladder for a roof $(yard "$TMP/c.log" 'a ladder for a roof') times and a log for a ladder $(yard "$TMP/c.log" 'a ladder'); a builder was handed a ladder or its log $(handed "$TMP/c.log" 'handed a builder one +([0-9]+);') times; $(standing "$TMP/c.log") hovels stand at the end, $(died "$TMP/c.log") dead"
if [ -z "$(state "$TMP/c.log")" ] || [ -z "$log_at" ] || [ "$made_after" = 0 ] || [ "$(yard "$TMP/c.log" 'a ladder for a roof')" != 0 ] \
   || [ "$(yard "$TMP/c.log" 'a ladder')" != 0 ] || [ "$(standing "$TMP/c.log")" -lt 1 ] || [ "$(died "$TMP/c.log")" != 0 ]; then
  echo "FAIL: $said"; FAIL=1
else
  echo "$said"
fi

# raw food
night() {    # FILE: three minutes at which somebody waited for food between ten at night and four in the morning
  awk '/^food: day / { h = $4 + 0 } $1 == "who:" && /waiting for food from the stockyard/ && (h >= 22 || h < 4) { n++ } END { print n + 0 }' "$1"
}
line_b() {
  echo "the band set out to eat raw food from the stockyard $(yard "$1" 'to eat raw') times; the stockman and the stockhands set out with food for the hungry $(handed "$1" 'raw food for the hungry +([0-9]+),') times and handed $(handed "$1" 'handed somebody a share +([0-9]+)') shares; $(died "$1") dead"
}
ok_b() {
  [ -n "$(state "$1")" ] && [ "$(yard "$1" 'to eat raw')" = 0 ] && [ "$(handed "$1" 'handed somebody a share +([0-9]+)')" -ge 20 ] \
    && [ "$(died "$1")" = 0 ]
}
said="raw food, $END_B days with no cook from the thirty-eighth morning: $(line_b "$TMP/b.log"); somebody waited for food in the night at $(night "$TMP/b.log") three minutes"
if ok_b "$TMP/b.log" && [ "$(night "$TMP/b.log")" = 0 ]; then echo "$said"; else echo "FAIL: $said"; FAIL=1; fi
said="with a third porter (two stockhands): $(line_b "$TMP/b_two.log")"
if ok_b "$TMP/b_two.log"; then echo "$said"; else echo "FAIL: $said"; FAIL=1; fi
said="with --no-rely-food $(line_b "$TMP/b_off.log")"
if [ "$(yard "$TMP/b_off.log" 'to eat raw')" = 0 ] || [ "$(handed "$TMP/b_off.log" 'handed somebody a share +([0-9]+)')" != 0 ]; then
  echo "FAIL: $said"; FAIL=1
else
  echo "$said"
fi
# (with nobody its stockman or stockhand the runner counts every take as the band's)
said="with no stockman and no stockhand from that morning either $(line_b "$TMP/b_none.log")"
if [ "$(yard "$TMP/b_none.log" 'to eat raw')" = 0 ] || [ "$(died "$TMP/b_none.log")" != 0 ]; then
  echo "FAIL: $said"; FAIL=1
else
  echo "$said"
fi

# the parts, each at the first three minutes its log has somebody at it
moments() {  # FILE PARTS-AWK: "part days who doing"
  awk '
    /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
    $1 == "who:" {
      d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
      p = ""
      if (d ~ /^fetching a log for the carpenter$/) p = "log_going"
      else if (d ~ /^carrying a log to the carpenter$/) p = "log_carrying"
      else if (d ~ /^waiting for a log from the stockyard for a shelf or a barrel$/) p = "log_waiting"
      else if (d ~ /^fetching a (ladder|log for a ladder) for a builder at a roof$/) p = "ladder_going"
      else if (d ~ /^carrying a (ladder|log for a ladder) to a builder at a roof$/) p = "ladder_carrying"
      else if (d ~ /^waiting for a ladder from the stockyard for /) p = "ladder_waiting"
      else if (d ~ /^fetching food for the hungry at the camp$/) p = "food_going"
      else if (d ~ /^carrying .* to the hungry at the camp$/) p = "food_carrying"
      else if (d ~ /^waiting for food from the stockyard$/) p = "food_waiting"
      if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
    }
    END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$1" | sort
}
moments "$TMP/a.log" | grep -E '^(log|ladder)_' > "$TMP/moments_a"
moments "$TMP/b.log" | grep -E '^food_' > "$TMP/moments_b"
for part in log_going log_carrying log_waiting ladder_going ladder_carrying ladder_waiting; do
  grep -q "^$part " "$TMP/moments_a" || { echo "FAIL: the straight run's log has nobody at this part at any three minutes: $part"; FAIL=1; }
done
for part in food_going food_carrying food_waiting; do
  grep -q "^$part " "$TMP/moments_b" || { echo "FAIL: the straight run's log has nobody at this part at any three minutes: $part"; FAIL=1; }
done
# (the orders of a run still to come when it is saved AT days in, their hours counted from there: a run on
# from a save is given them as the straight run was.  Until 2026-12-09 it was given none: every moment
# saved at lay after its run's order, until a cart took sixteen loads and the carpenter's first log of the
# thirty-seventh morning was carried an hour before the second housing line was pulled; the run on had
# no second line then and ended in another state)
later_left() {   # AT ORDERS
  awk -v a="$1" -v s="$2" 'BEGIN {
    n = split(s, w, " "); t = sprintf("%.0f", a * 24.0 / 0.05) * 0.05; out = ""; keep = 0
    for (i = 1; i <= n; i++) {
      if (w[i] == "--later") { h = w[i + 1] - t; keep = (h > 0.0001); if (keep) out = out " --later " sprintf("%.4f", h); i++ }
      else if (keep) out = out " " w[i]
    }
    print out }'
}
run_on() {   # MOMENTS END ORDERS STATE
  while read -r part at doing; do
    ( left=$(awk -v e=$2 -v a=$at 'BEGIN { printf "%.6f", e - a }')
      tools/played_before.sh $at --log-hours 24 $3 $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
        && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $(later_left "$at" "$3") $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
      got=$(grep '^state: ' "$TMP/on_$part.log")
      if [ -n "$got" ] && [ "$got" = "$4" ]; then
        echo "saved at $at days, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
      else
        echo "FAIL: saved at $at days, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $4" > "$TMP/r_$part"
      fi ) &
  done < "$1"
}
run_on "$TMP/moments_a" $END_A "$LINE" "$(state "$TMP/a.log")"
run_on "$TMP/moments_b" $END_B "$NOCOOK" "$(state "$TMP/b.log")"
wait
for part in log_going log_carrying log_waiting ladder_going ladder_carrying ladder_waiting food_going food_carrying food_waiting; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
[ -n "$KEEP" ] && cp -r "$TMP" "$KEEP" ; rm -rf "$TMP"
exit $FAIL
