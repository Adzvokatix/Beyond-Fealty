#!/bin/bash
# The stockyard the state change, its second piece: what a house being built takes, and a bed's straw, taken
# out by hand by the stockman and the stockhands (his sixth step of 2026-11-28, "after that they rely on the
# stockhands for goods"; his "go on" of 2026-12-08; Castle.Colony.Set_Rely_Build and Set_Rely_Beds, on by
# default; --no-rely-build, --no-rely-beds: a builder, and whoever has a bed to make, takes for itself, as
# before).
# It asks whether the thing works, not what it does to the band (his word of 2026-12-08: "we are testing
# their functionality no their impact").  In the game as it is played the hovels are all built before the
# storehouse stands: here, as in tools/deliveries.sh, the player pulls a second housing line on the
# thirty-seventh morning (--later 408 housing-pull 1284 1058 1318 1058 2), 30 days (at 23, where
# tools/deliveries.sh ends, the second line's first hovels are at their roofs, a day either way).
# It fails unless, with the rules: nobody but the stockman and the stockhands set out to take wood, straw or
# stone for a house, or straw for a bed, from a place of the stockyard's (its staging among them); the
# stockman and the stockhands set out with a load for a house five times at the least and put five loads or
# more down before a door; a hovel of the second line stands at the end (nine or more standing: the first
# line has room for eight); they made one bed at the least for somebody else; nobody died.  Unless, with
# --no-rely-build --no-rely-beds, they set out for neither and a builder took from the stockyard for its house
# (the old way, which the rule is for).
# Then the straight run saved at the first three minutes at which its log has one of them going for a load
# for a house, carrying it there, a builder waiting for one, and one of them with straw for somebody's bed,
# each loaded and run on to the end: the straight run's state.  It fails if the log has no such moment.
#   tools/rely_out.sh        (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=30.0
MORE="--later 408 housing-pull 1284 1058 1318 1058 2"
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.05 $MORE $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh $END --store-stats $MORE --no-rely-build --no-rely-beds $EXTRA > "$TMP/none.log" 2>&1 &
wait
# "a hovel being built 15 / 0 / 6;" of the runner's line: from behind the staging, off it, off a stockpile
taken() { grep '^taken by the band' "$1" | tail -n 1 | grep -o "$2 [0-9]* / [0-9]* / [0-9]*" | sed -E "s/^$2 //; s| / | |g"; }
out() { grep '^taken out by hand' "$1" | tail -n 1 | sed -E "s/.*$2.*/\1/"; }
standing() { grep '^housing:' "$1" | tail -n 1 | sed -E 's/^housing: ([0-9]+) standing.*/\1/'; }
read -r house_in house_st house_pile <<< "$(taken "$TMP/with.log" 'a hovel being built')"
read -r bed_in bed_st bed_pile <<< "$(taken "$TMP/with.log" 'a bed')"
set_out=$(out "$TMP/with.log" 'house being built set out +([0-9]+) times')
put=$(out "$TMP/with.log" 'before a door +([0-9]+) loads')
beds=$(out "$TMP/with.log" 'beds so made +([0-9]+);')
stood=$(standing "$TMP/with.log")
died=$(grep -c 'has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
said="taken out by hand, $END days with a second housing line: for a house being built the band set out to take ${house_in:-0} times from behind the staging and ${house_st:-0} off it, for a bed ${bed_in:-0} and ${bed_st:-0}; the stockman and the stockhands set out with a load for a house ${set_out:-?} times and put ${put:-?} loads down before a door, and made ${beds:-?} beds for others; ${stood:-?} hovels standing at the end, $died dead"
if [ -z "$state" ] || [ "${house_in:-0}" != 0 ] || [ "${house_st:-0}" != 0 ] || [ "${bed_in:-0}" != 0 ] || [ "${bed_st:-0}" != 0 ] \
   || [ "${set_out:-0}" -lt 5 ] || [ "${put:-0}" -lt 5 ] || [ "${beds:-0}" -lt 1 ] || [ "${stood:-0}" -lt 9 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi
read -r house0_in house0_st house0_pile <<< "$(taken "$TMP/none.log" 'a hovel being built')"
set_out0=$(out "$TMP/none.log" 'house being built set out +([0-9]+) times')
beds0=$(out "$TMP/none.log" 'beds so made +([0-9]+);')
said0="with --no-rely-build --no-rely-beds a builder set out to take for its house ${house0_in:-0} times from behind the staging and ${house0_st:-0} off it; the stockman and the stockhands set out with a load for a house ${set_out0:-?} times and made ${beds0:-?} beds for others"
if [ $(( ${house0_in:-0} + ${house0_st:-0} )) = 0 ] || [ "${set_out0:-1}" != 0 ] || [ "${beds0:-1}" != 0 ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi

# the parts, each at the first three minutes the log has somebody at it
awk '
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
  $1 == "who:" {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    p = ""
    if (d ~ /^fetching .* for a hovel being built$/) p = "going"
    else if (d ~ /^carrying .* to a hovel being built$/) p = "carrying"
    else if (d ~ /^waiting for a load from the stockyard for /) p = "waiting"
    else if (d ~ /^(fetching straw for somebody.s bed|carrying straw to where somebody sleeps)$/) p = "bedding"
    if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$TMP/with.log" | sort > "$TMP/moments"
for part in going carrying waiting bedding; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has nobody at this part at any three minutes: $part"
    FAIL=1
  fi
done
while read -r part at doing; do
  ( left=$(awk -v e=$END -v a=$at 'BEGIN { printf "%.6f", e - a }')
    tools/played_before.sh $at --log-hours 24 $MORE $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
    got=$(grep '^state: ' "$TMP/on_$part.log")
    if [ -n "$got" ] && [ "$got" = "$state" ]; then
      echo "saved at $at days, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
    else
      echo "FAIL: saved at $at days, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $state" > "$TMP/r_$part"
    fi ) &
done < "$TMP/moments"
wait
for part in going carrying waiting bedding; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
rm -rf "$TMP"
exit $FAIL
