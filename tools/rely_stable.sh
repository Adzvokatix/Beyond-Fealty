#!/bin/bash
# The stockyard the state change, its third piece: what the stable takes (a log and straw while it is
# built, stone for its banks' walls, the horses' straw) taken from the stockyard by the stockman and the
# stockhands alone (his sixth step of 2026-11-28; his "go on" of 2026-12-08; Castle.Colony.Set_Rely_Stable,
# on by default; --no-rely-stable: anyone takes for it there, as before).
# It asks whether the thing works, not what it does to the band (his word of 2026-12-08).  In the game as it
# is played the stable is put down on the second morning and stands before the storehouse does: here it is
# put down on the thirty-seventh morning (STABLE_AT=408, tools/played_before.sh), 30 days.
# It fails unless, with the rule: nobody but the stockman and the stockhands set out to take anything for
# the stable from a place of the stockyard's (its staging among them); they set out for its building or its
# walls five times at the least, and with straw for the horses once at the least; the stable's building and
# pen stand at the end; nobody died.  Unless, with --no-rely-stable, the band took for it from the stockyard
# and they set out for neither (the old way, which the rule is for).
# Then the straight run saved at the first three minutes at which its log has the stockman or a stockhand
# going for something for the stable being built, carrying it there, and going for straw for the horses,
# each loaded and run on to the end: the straight run's state.  It fails if the log has no such moment.
#   tools/rely_stable.sh        (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
export STABLE_AT=408
TMP=$(mktemp -d)
END=30.0
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.05 $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-rely-stable $EXTRA > "$TMP/none.log" 2>&1 &
wait
taken() { grep '^taken by the band' "$1" | tail -n 1 | grep -o "$2 [0-9]* / [0-9]* / [0-9]*" | sed -E "s/^$2 //; s| / | |g"; }
out() { grep '^taken out by hand' "$1" | tail -n 1 | sed -E "s/.*$2.*/\1/"; }
read -r st_in st_st st_pile <<< "$(taken "$TMP/with.log" 'the stable')"
set_out=$(out "$TMP/with.log" 'building and walls set out +([0-9]+) times')
fodder=$(out "$TMP/with.log" 'straw for the horses +([0-9]+)$')
stands=$(grep '^the stable:' "$TMP/with.log" | tail -n 1 | grep -c 'its building and its pen stand')
died=$(grep -c 'has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
said="the stable's goods, $END days, the stable put down on the thirty-seventh morning: for the stable the band set out to take ${st_in:-0} times from behind the staging and ${st_st:-0} off it; the stockman and the stockhands set out for its building and walls ${set_out:-?} times and with straw for the horses ${fodder:-?}; the stable $([ "$stands" = 1 ] && echo stands || echo 'does not stand') at the end, $died dead"
if [ -z "$state" ] || [ "${st_in:-0}" != 0 ] || [ "${st_st:-0}" != 0 ] || [ "${set_out:-0}" -lt 5 ] || [ "${fodder:-0}" -lt 1 ] \
   || [ "$stands" != 1 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi
read -r st0_in st0_st st0_pile <<< "$(taken "$TMP/none.log" 'the stable')"
set_out0=$(out "$TMP/none.log" 'building and walls set out +([0-9]+) times')
fodder0=$(out "$TMP/none.log" 'straw for the horses +([0-9]+)$')
said0="with --no-rely-stable the band set out to take for the stable ${st0_in:-0} times from behind the staging and ${st0_st:-0} off it; the stockman and the stockhands set out for its building and walls ${set_out0:-?} times and with straw for the horses ${fodder0:-?}"
if [ $(( ${st0_in:-0} + ${st0_st:-0} )) = 0 ] || [ "${set_out0:-1}" != 0 ] || [ "${fodder0:-1}" != 0 ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi

keeper=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockman ([A-Za-z]+).*/\1/')
hand=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockhands ([A-Za-z]+).*/\1/')
awk -v a="$keeper" -v b="$hand" '
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
  $1 == "who:" && ($2 == a "," || $2 == b ",") {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    p = ""
    if (d ~ /^fetching (a log|straw) for the stable being built$/) p = "going"
    else if (d ~ /^carrying (a log|straw) to the stable being built$/) p = "carrying"
    else if (d ~ /^fetching straw for the horses$/) p = "fodder"
    if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$TMP/with.log" | sort > "$TMP/moments"
for part in going carrying fodder; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has $keeper and $hand at this part at no three minutes: $part"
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
for part in going carrying fodder; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
rm -rf "$TMP"
exit $FAIL
