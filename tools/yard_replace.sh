#!/bin/bash
# A stockyard replaced (stage 6c, the rest of his second step of 2026-11-28: "if the player tries to remove
# the stockyard, they need to have built somewhere for stockyard goods and carts and stuff to go, so if they
# haven't built the replacement location yet, it should say something like, there is nowhere to put the
# resources or something, if they have they can mark it for removal and they can move everything to the new
# location, then begin the deconstruction"; "it can move laterally to another stockyard ... but not back to a
# stockpile"; Castle.Colony.Set_Yard_Replace, on by default; --no-yard-replace: the stockyard is placed once
# and never removed, as before).
# It asks whether the thing works, not what it does to the band (his word of 2026-12-08).  The game as it is
# played, 42 days: a second stockyard put down west of the first on the thirty-seventh morning (408 h), the
# first ordered removed twelve hours later (refused: the second's storehouse does not stand yet) and again
# on the forty-ninth morning (696 h).
# It fails unless: the second is put down and the first order is refused in his words; the second order is
# taken and the second is the stockyard in use from then; the stockman and the stockhands carry twenty loads
# or more out of the first and none of them is put down outside a stockyard; the first's storehouse is taken
# down only once it is empty, and at the end the first is gone, no block of its storehouse's blueprint and
# nothing but ground standing over its floor, its yard's beaten ground left as ground; nobody else took anything for the pot or the fire from either
# stockyard, the stockman or a stockhand brings to the pot after the first is gone, and nobody died.
# Unless, with --no-yard-replace, the second is refused ("placed once") and so is the order to remove.
# Unless the replacement itself, ordered removed while its storehouse is being built (450 h), is taken down
# and gone, the first still the one in use.
# Then the straight run saved at the first three minutes at which its log has somebody building the new
# storehouse, the stockman or a stockhand fetching a load out of the stockyard that is to go, a stockhand
# loading a cart there, and somebody taking the old storehouse down, each loaded and run on (the orders still
# to come given again) to the end: the straight run's state.  It fails if the log has no such moment.
#   tools/yard_replace.sh        (about four minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=42.0
PUT=408; EARLY=420; GO=696
SPOT="1212 1041 4"
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.05 --later $PUT stockyard-box $SPOT \
  --later $EARLY remove-stockpile 3 --later $GO remove-stockpile 3 $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh 30 --store-stats --no-yard-replace --later $PUT stockyard-box $SPOT \
  --later $EARLY remove-stockpile 3 $EXTRA > "$TMP/none.log" 2>&1 &
tools/played_before.sh 30 --store-stats --later $PUT stockyard-box $SPOT --later 450 remove-stockpile 7 $EXTRA > "$TMP/spare.log" 2>&1 &
wait
later() { grep "^later, after $2.0 h: " "$1" | head -n 1 | sed -E 's/^later, after [0-9.]+ h: //'; }
taken() { grep '^taken by the band' "$1" | tail -n 1 | grep -o "$2 [0-9]* / [0-9]* / [0-9]*" | sed -E "s/^$2 //; s| / | |g"; }
rep() { grep '^a stockyard replaced' "$1" | tail -n 1; }
num() { rep "$1" | sed -nE "s/.*$2.*/\1/p"; }

put=$(later "$TMP/with.log" $PUT)
early=$(later "$TMP/with.log" $EARLY)
go=$(later "$TMP/with.log" $GO)
moved=$(num "$TMP/with.log" 'the stockhands +([0-9]+) loads')
astray=$(num "$TMP/with.log" 'loads, +([0-9]+) of them put down outside')
left=$(num "$TMP/with.log" 'taken down +([0-9]+) blocks of its blueprint')
over=$(num "$TMP/with.log" 'and +([0-9]+) blocks of anything but ground')
holes=$(num "$TMP/with.log" 'and +([0-9]+) blocks of its yard.s beaten ground were air')
in_use=$(num "$TMP/with.log" 'in use zone +([0-9]+) \(its storehouse standing\)')
gone=$(rep "$TMP/with.log" | grep -c 'ordered removed: none;.*it was gone on day')
empty_at=$(rep "$TMP/with.log" | sed -nE 's/.*began to come down on day +([0-9]+) at ([0-9.]+) h.*/\1 \2/p')
read -r pot_in pot_st pot_pile <<< "$(taken "$TMP/with.log" 'the pot')"
read -r fire_in fire_st fire_pile <<< "$(taken "$TMP/with.log" 'the fire')"
died=$(grep -c 'has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
keeper=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockman ([A-Za-z]+).*/\1/')
hand=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockhands ([A-Za-z]+).*/\1/')
# the moments of the straight run's log (hours of the run, by its "food:" lines), and what it shows of order:
# nobody takes the old storehouse down before it is empty; the stockman or a stockhand brings to the pot after
awk -v a="$keeper" -v b="$hand" -v go=$GO -v ed="${empty_at% *}" -v eh="${empty_at#* }" '
  BEGIN { te = (ed - 20) * 24 + eh - 7; if (te < 0) te += 60 * 24 }
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
  $1 == "who:" {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    p = ""
    if (d ~ /the new storehouse/ && t > 408 && t < go) p = "building"
    else if (d ~ /taking down the old storehouse/) { p = "razing"; if (t < te - 0.06) early++ }
    else if ($2 == a "," || $2 == b ",") {
      if (d ~ /^fetching .* out of the stockyard that is to go$/) p = "fetching"
      else if (d ~ /^putting .* on the .* cart$/ && t > go) p = "carting"
      else if (d ~ /(for|to) the pot$/ && t > te + 48) pot++
    }
    if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p]
        printf "early %d\npot %d\n", early, pot > "/dev/stderr" }' "$TMP/with.log" 2> "$TMP/order" | sort > "$TMP/moments"
raze_early=$(sed -n 's/^early //p' "$TMP/order")
pot_after=$(sed -n 's/^pot //p' "$TMP/order")
said="a stockyard replaced, $END days: the second $put; the first ordered removed with no replacement standing: $early; ordered removed again: $go; the stockman and the stockhands carried ${moved:-?} loads out of it, ${astray:-?} of them put down outside a stockyard; its storehouse was being taken down at ${raze_early:-?} three minutes before it was empty; at the end the stockyard in use is zone ${in_use:-?}, the first $([ "$gone" = 1 ] && echo 'is gone' || echo 'is not gone'), ${left:-?} blocks of its storehouse's blueprint and ${over:-?} of anything but ground standing over its floor, ${holes:-?} blocks of its yard's beaten ground air; for the pot the band set out to take ${pot_in:-0} times from behind a staging and ${pot_st:-0} off one, for the fire ${fire_in:-0} and ${fire_st:-0}; the stockman or a stockhand was bringing to the pot at ${pot_after:-0} three minutes from two days after; $died dead"
if [ -z "$state" ] || [ "${put#stockyard put down}" = "$put" ] || [ "${early#*there is nowhere to put its stores}" = "$early" ] \
   || [ "${go#stockyard 3 is to go: the stockyard in use is now zone 7}" = "$go" ] \
   || [ "${moved:-0}" -lt 20 ] || [ "${astray:-1}" != 0 ] || [ "${raze_early:-1}" != 0 ] || [ "$in_use" != 7 ] || [ "$gone" != 1 ] \
   || [ "${left:-1}" != 0 ] || [ "${over:-1}" != 0 ] || [ "${holes:-1}" != 0 ] || [ "${pot_in:-0}" != 0 ] || [ "${pot_st:-0}" != 0 ] \
   || [ "${fire_in:-0}" != 0 ] || [ "${fire_st:-0}" != 0 ] || [ "${pot_after:-0}" -lt 1 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi

put0=$(later "$TMP/none.log" $PUT)
early0=$(later "$TMP/none.log" $EARLY)
said0="with --no-yard-replace the second: $put0; the first ordered removed: $early0"
if [ "${put0#*the stockyard is placed once}" = "$put0" ] || [ "${early0#*the stockyard is not removed}" = "$early0" ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi

go1=$(later "$TMP/spare.log" 450)
in_use1=$(num "$TMP/spare.log" 'in use zone +([0-9]+) \(its storehouse standing\)')
gone1=$(rep "$TMP/spare.log" | grep -c 'not yet in use: none; ordered removed: none;.*it was gone on day')
left1=$(num "$TMP/spare.log" 'taken down +([0-9]+) blocks of its blueprint')
over1=$(num "$TMP/spare.log" 'and +([0-9]+) blocks of anything but ground')
said1="the replacement itself ordered removed while it was being built: $go1; at the end the stockyard in use is zone ${in_use1:-?}, the replacement $([ "$gone1" = 1 ] && echo 'is gone' || echo 'is not gone'), ${left1:-?} blocks of its storehouse's blueprint and ${over1:-?} of anything but ground standing over its floor, $(grep -c 'has died' "$TMP/spare.log") dead"
if [ "$in_use1" != 3 ] || [ "$gone1" != 1 ] || [ "${left1:-1}" != 0 ] || [ "${over1:-1}" != 0 ] || grep -q 'has died' "$TMP/spare.log"; then
  echo "FAIL: $said1"
  FAIL=1
else
  echo "$said1"
fi

for part in building fetching carting razing; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has this part at no three minutes: $part"
    FAIL=1
  fi
done
while read -r part at doing; do
  ( left=$(awk -v e=$END -v a=$at 'BEGIN { printf "%.6f", e - a }')
    # (the orders still to come, counted from the load)
    more=$(awk -v a=$at -v e=$EARLY -v g=$GO 'BEGIN { h = a * 24
      if (e > h) printf "--later %.4f remove-stockpile 3 ", e - h
      if (g > h) printf "--later %.4f remove-stockpile 3 ", g - h }')
    tools/played_before.sh $at --log-hours 24 --later $PUT stockyard-box $SPOT --later $EARLY remove-stockpile 3 \
        --later $GO remove-stockpile 3 $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $more $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
    got=$(grep '^state: ' "$TMP/on_$part.log")
    if [ -n "$got" ] && [ "$got" = "$state" ]; then
      echo "saved at $at days, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
    else
      echo "FAIL: saved at $at days, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $state" > "$TMP/r_$part"
    fi ) &
done < "$TMP/moments"
wait
for part in building fetching carting razing; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
if [ -n "$KEEP" ]; then cp -r "$TMP" "$KEEP"; fi
rm -rf "$TMP"
exit $FAIL
