#!/bin/bash
# The stockyard the state change, its first piece: the camp's goods (his sixth step of 2026-11-28, "The
# stockyard is the state change for how serfs depend on the logistics network, before that they can transport
# on their own, after that they rely on the stockhands for goods", and "the serfs don't enter into the
# stockyard/storehouse to get resources, the stockman does that"; stage 6c, 2026-12-07;
# Castle.Colony.Set_Rely, on by default; --no-rely: anyone takes from any place, as before).
# The game as it is played (tools/played_before.sh), 41 days, to the end of its winter.
# It fails unless, the storehouse standing, nobody but the stockman and the stockhands set out to take
# anything for the pot or the fire from a place of the stockyard's (its staging among them), they set out
# for the camp's fifty times at the least, and thirteen live with nobody dead (a line of somebody starving,
# and the member-hours with an empty belly by tools/belly.py, are said, not held: the band's hunger is read
# beside the game without the rule, which is said too); unless with --no-rely the band takes for the pot from
# the stockyard and the stockman and the stockhands bring nothing (what the rule is for).
# Then the straight run saved at the first half hour at which its log has the stockman or a stockhand at each
# part of bringing something to the camp (going for it, carrying it there, putting it in), each loaded and
# run on to the end: the straight run's state (nothing of the rule is saved but what each is doing).  It
# fails if its log has no such half hour for a part.
#   tools/rely.sh              (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=41.0
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.5 $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh $END --store-stats --log-hours 0.5 --no-rely $EXTRA > "$TMP/none.log" 2>&1 &
wait
# "the pot 154 / 37 / 23;" of the runner's line: from behind the staging, off it, off a stockpile
taken() { grep '^taken by the band' "$1" | tail -n 1 | grep -o "$2 [0-9]* / [0-9]* / [0-9]*" | sed -E "s/^$2 //; s| / | |g"; }
brought() { grep '^taken by the band' "$1" | tail -n 1 | sed -E "s/.*set out for the camp's +([0-9]+) times.*/\1/"; }
living() { grep '^food:' "$1" | tail -n 1 | sed -E 's/.*: +([0-9]+) living.*/\1/'; }
belly() { python3 tools/belly.py "$1" | sed -E 's/.*empty-belly member-hours +([0-9]+).*/\1/'; }
# how fed the band was over every half hour of the log: the least fed of it at its lowest, and the band's mean
fed() { grep '^food:' "$1" | sed -E 's/.*fed ([0-9]+)\/([0-9]+) %.*/\1 \2/' \
          | awk '{ if (m == "" || $1 < m) m = $1; s += $2; n++ } END { printf "the least fed %d %% at its lowest, the band %.1f %% on the mean", m, s / n }'; }
read -r pot_in pot_st pot_pile <<< "$(taken "$TMP/with.log" 'the pot')"
read -r fire_in fire_st fire_pile <<< "$(taken "$TMP/with.log" 'the fire')"
n=$(brought "$TMP/with.log"); alive=$(living "$TMP/with.log")
died=$(grep -c 'has died' "$TMP/with.log"); starving=$(grep -c 'starving' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
said="the camp's goods, $END days: for the pot the band set out to take ${pot_in:-0} times from behind the staging, ${pot_st:-0} off it, ${pot_pile:-0} off a stockpile; for the fire ${fire_in:-0}, ${fire_st:-0} and ${fire_pile:-0}; the stockman and the stockhands set out for the camp's ${n:-?} times; ${alive:-?} living, $died dead, $starving lines of somebody starving, $(belly "$TMP/with.log") member-hours with an empty belly by the half hour; $(fed "$TMP/with.log")"
if [ -z "$state" ] || [ "${pot_in:-0}" != 0 ] || [ "${pot_st:-0}" != 0 ] || [ "${fire_in:-0}" != 0 ] || [ "${fire_st:-0}" != 0 ] \
   || [ "${n:-0}" -lt 50 ] || [ "$alive" != 13 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi
read -r pot0_in pot0_st pot0_pile <<< "$(taken "$TMP/none.log" 'the pot')"
n0=$(brought "$TMP/none.log")
said0="with --no-rely the band set out to take for the pot ${pot0_in:-0} times from behind the staging and ${pot0_st:-0} off it; the stockman and the stockhands set out for the camp's ${n0:-?} times; $(living "$TMP/none.log") living, $(belly "$TMP/none.log") member-hours with an empty belly by the half hour; $(fed "$TMP/none.log")"
if [ "${pot0_in:-0}" = 0 ] || [ "${n0:-1}" != 0 ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi

# the parts of bringing something to the camp, each at the first half hour the log has the stockman or a
# stockhand at it
keeper=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockman ([A-Za-z]+).*/\1/')
hand=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockhands ([A-Za-z]+).*/\1/')
awk -v a="$keeper" -v b="$hand" '
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
  $1 == "who:" && ($2 == a "," || $2 == b ",") {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    p = ""
    if (d ~ /^fetching .* for the (pot|fire)$/) p = "going"
    else if (d ~ /^(taking .* to the pot|carrying a log to the fire)$/) p = "carrying"
    else if (d ~ /^(putting .* in the pot|stacking firewood|putting a log on the fire)$/) p = "putting"
    if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$TMP/with.log" | sort > "$TMP/moments"
for part in going carrying putting; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has $keeper and $hand at no half hour of this part of bringing something to the camp: $part"
    FAIL=1
  fi
done
while read -r part at doing; do
  ( left=$(awk -v e=$END -v a=$at 'BEGIN { printf "%.6f", e - a }')
    tools/played_before.sh $at --log-hours 24 $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
    got=$(grep '^state: ' "$TMP/on_$part.log")
    if [ -n "$got" ] && [ "$got" = "$state" ]; then
      echo "saved at $at days, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
    else
      echo "FAIL: saved at $at days, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $state" > "$TMP/r_$part"
    fi ) &
done < "$TMP/moments"
wait
for part in going carrying putting; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
rm -rf "$TMP"
exit $FAIL
