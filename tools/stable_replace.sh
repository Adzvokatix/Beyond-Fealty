#!/bin/bash
# A stable replaced (stage 6c, the rest of his second step of 2026-11-28, as his words on the stockyard are
# read for the stable: a replacement built, then "mark it for removal and they can move everything to the new
# location, then begin the deconstruction"; Castle.Colony.Set_Stable_Replace, on by default;
# --no-stable-replace: the stable is placed once and never removed, as before).
# It asks whether the thing works, not what it does to the band (his word of 2026-12-08).  The game as it is
# played, 26 days: a second stable put down west of the first on the thirty-seventh morning (409 h), the
# first ordered removed an hour later (refused: the second does not stand yet) and again on the thirty-ninth
# morning (456 h).  (Before the winter: later the stockhand's cart has nothing to go out for.)
# It fails unless: the second is put down and the first order is refused in his words; the second order is
# taken and the second is the stable in use from then; at the end both horses and both carts stand on its
# ground, the first is gone, no block of it standing and nothing a stable is built of over its ground (read
# from the world); nobody was taking it down while a horse or a cart was on it; after it is gone a stockhand
# still goes for a horse on its round, a cart is still taken out, and straw is still brought for the horses;
# nobody died.
# Unless, with --no-stable-replace, the second is refused ("placed once") and so is the order to remove.
# Unless the replacement itself, ordered removed while it is being built (416 h, about half built), is taken
# down and gone,
# the first still the one in use with both horses and both carts.
# Unless two stables beside a path at 45 degrees are replaced so too, and a save with the second half built
# and one with the first coming down run on to the straight run's state.
# Then the straight run saved at the first three minutes at which its log has somebody building the new
# stable, a horse or a cart being brought over, and somebody taking the old stable down, each loaded and run
# on (the orders still to come given again) to the end: the straight run's state.  It fails if the log has
# no such moment.
#   tools/stable_replace.sh        (about three minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
#   SPOT="X Y WAY" FIRST=zone SECOND=zone   another place for the second stable, and the two zones' numbers
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=26.0
PUT=409; EARLY=410; GO=456
HALF=416     # (the replacement itself ordered removed: seven hours into its building, about half built)
SPOT=${SPOT:-1205 1058 2}
FIRST=${FIRST:-6}; SECOND=${SECOND:-7}
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.05 --later $PUT stable-box $SPOT \
  --later $EARLY remove-stockpile $FIRST --later $GO remove-stockpile $FIRST $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh 20 --store-stats --no-stable-replace --later $PUT stable-box $SPOT \
  --later $EARLY remove-stockpile $FIRST $EXTRA > "$TMP/none.log" 2>&1 &
tools/played_before.sh 24 --store-stats --later $PUT stable-box $SPOT --later $HALF remove-stockpile $SECOND $EXTRA > "$TMP/spare.log" 2>&1 &
wait
later() { grep "^later, after $2.0 h: " "$1" | head -n 1 | sed -E 's/^later, after [0-9.]+ h: //'; }
rep() { grep '^a stable replaced' "$1" | tail -n 1; }
num() { rep "$1" | sed -nE "s/.*$2.*/\1/p"; }

put=$(later "$TMP/with.log" $PUT)
early=$(later "$TMP/with.log" $EARLY)
go=$(later "$TMP/with.log" $GO)
in_use=$(num "$TMP/with.log" 'in use zone +([0-9]+) \(standing\)')
horses=$(num "$TMP/with.log" 'standing\), +([0-9]+) horses and')
carts=$(num "$TMP/with.log" 'horses and +([0-9]+) carts on its ground')
bouts=$(num "$TMP/with.log" 'bouts of taking one down +([0-9]+)')
left=$(num "$TMP/with.log" 'as it went +([0-9]+) blocks of it still stood')
over=$(num "$TMP/with.log" 'and +([0-9]+) blocks of timber, plank, thatch or daub')
gone=$(rep "$TMP/with.log" | grep -c 'ordered removed: none;.*it was gone on day')
empty_at=$(rep "$TMP/with.log" | sed -nE 's/.*no horse or cart was left on it on day +([0-9]+) at ([0-9.]+) h.*/\1 \2/p')
gone_at=$(rep "$TMP/with.log" | sed -nE 's/.*it was gone on day +([0-9]+) at ([0-9.]+) h.*/\1 \2/p')
died=$(grep -c 'has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
# the moments of the straight run's log (hours of the run, by its "food:" lines), and what it shows of order
awk -v put=$PUT -v go=$GO -v ed="${empty_at% *}" -v eh="${empty_at#* }" -v gd="${gone_at% *}" -v gh="${gone_at#* }" '
  BEGIN { te = (ed - 20) * 24 + eh - 7; if (te < 0) te += 60 * 24
          tg = (gd - 20) * 24 + gh - 7; if (tg < 0) tg += 60 * 24 }
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; if (t < 0) t += 60 * 24 }
  $1 == "who:" {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    p = ""
    if (d ~ /^(going to build|building) the stable$/ && t > put && t < go) p = "building"
    else if (d ~ /taking down the old stable/) { p = "razing"; if (t < te - 0.06) early++ }
    else if (t > go && t < go + 3 && d ~ /(to draw the .* cart to the stable|leading a horse (in|into|to) )/) p = "moving"
    if (t > tg) {
      if (d ~ /^going for a horse (in its stall|to put it in its stall)$/) round++
      if (d ~ /^leading a horse with the .* cart to (a stockpile|the storehouse)/) trip++
      if (d ~ /straw (for the horses|to the stable.s)/) straw++
    }
    if (p != "" && !(p in at)) { at[p] = t; what[p] = $2 " " d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p]
        printf "early %d\nround %d\ntrip %d\nstraw %d\n", early, round, trip, straw > "/dev/stderr" }' "$TMP/with.log" 2> "$TMP/order" | sort > "$TMP/moments"
raze_early=$(sed -n 's/^early //p' "$TMP/order")
round=$(sed -n 's/^round //p' "$TMP/order")
trip=$(sed -n 's/^trip //p' "$TMP/order")
straw=$(sed -n 's/^straw //p' "$TMP/order")
said="a stable replaced, $END days: the second $put; the first ordered removed with no replacement standing: $early; ordered removed again: $go; at the end the stable in use is zone ${in_use:-?} with ${horses:-?} horses and ${carts:-?} carts on its ground, the first $([ "$gone" = 1 ] && echo 'is gone' || echo 'is not gone') after ${bouts:-?} bouts of taking it down, ${left:-?} blocks of it standing and ${over:-?} of what a stable is built of over its ground; somebody was taking it down at ${raze_early:-?} three minutes before no horse or cart was on it; after it was gone a stockhand was going for a horse on its round at ${round:-0} three minutes, leading a cart out at ${trip:-0}, and straw was on its way to the horses at ${straw:-0}; $died dead"
if [ -z "$state" ] || [ "${put#stable put down}" = "$put" ] || [ "${early#*there is nowhere to put its horses and carts}" = "$early" ] \
   || [ "${go#stable $FIRST is to go: the stable in use is now zone $SECOND}" = "$go" ] \
   || [ "$in_use" != "$SECOND" ] || [ "$horses" != 2 ] || [ "$carts" != 2 ] || [ "$gone" != 1 ] || [ "${bouts:-0}" -lt 1 ] \
   || [ "${left:-1}" != 0 ] || [ "${over:-1}" != 0 ] || [ "${raze_early:-1}" != 0 ] \
   || [ "${round:-0}" -lt 1 ] || [ "${trip:-0}" -lt 1 ] || [ "${straw:-0}" -lt 1 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi

put0=$(later "$TMP/none.log" $PUT)
early0=$(later "$TMP/none.log" $EARLY)
said0="with --no-stable-replace the second: $put0; the first ordered removed: $early0"
if [ "${put0#*the stable is placed once}" = "$put0" ] || [ "${early0#*the stable is not removed}" = "$early0" ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi

go1=$(later "$TMP/spare.log" $HALF)
in_use1=$(num "$TMP/spare.log" 'in use zone +([0-9]+) \(standing\)')
horses1=$(num "$TMP/spare.log" 'standing\), +([0-9]+) horses and')
carts1=$(num "$TMP/spare.log" 'horses and +([0-9]+) carts on its ground')
gone1=$(rep "$TMP/spare.log" | grep -c 'not yet in use: none; ordered removed: none;.*it was gone on day')
left1=$(num "$TMP/spare.log" 'as it went +([0-9]+) blocks of it still stood')
over1=$(num "$TMP/spare.log" 'and +([0-9]+) blocks of timber, plank, thatch or daub')
said1="the replacement itself ordered removed while it was being built: $go1; at the end the stable in use is zone ${in_use1:-?} with ${horses1:-?} horses and ${carts1:-?} carts, the replacement $([ "$gone1" = 1 ] && echo 'is gone' || echo 'is not gone'), ${left1:-?} blocks of it standing and ${over1:-?} of what a stable is built of over its ground, $(grep -c 'has died' "$TMP/spare.log") dead"
if [ "$in_use1" != "$FIRST" ] || [ "$horses1" != 2 ] || [ "$carts1" != 2 ] || [ "$gone1" != 1 ] || [ "${left1:-1}" != 0 ] \
   || [ "${over1:-1}" != 0 ] || grep -q 'has died' "$TMP/spare.log"; then
  echo "FAIL: $said1"
  FAIL=1
else
  echo "$said1"
fi

# Beside a path at 45 degrees, where a stable's building is drawn turned and walked where it is drawn (the
# first site of tools/turned_stable.sh, the second stable across the path on the fourth morning, the first
# ordered removed on the seventh; ten days), and saved with the second half built and the first coming down
T45="--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --camp 1172 1082 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --stockpile 1180 1075 1190 1065 --path 1176 1076 1146 1046 --stable-box 1156.2 1065.8 1"
"$BIN/colony_run" $T45 --days 10 --log-hours 24 --store-stats --later 72 stable-box 1165.8 1056.2 5 --later 144 remove-stockpile 2 $EXTRA > "$TMP/t45.log" 2>&1 &
for at in 3.25 6.125; do
  ( more=$(awk -v a=$at 'BEGIN { h = a * 24; if (144 > h) printf "--later %.4f remove-stockpile 2", 144 - h }')
    "$BIN/colony_run" $T45 --days $at --log-hours 24 --later 72 stable-box 1165.8 1056.2 5 --later 144 remove-stockpile 2 $EXTRA \
        --save "$TMP/t45_$at.castle" > "$TMP/t45_save_$at.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/t45_$at.castle" --days "$(awk -v a=$at 'BEGIN { printf "%.4f", 10 - a }')" \
           --log-hours 24 $more $EXTRA > "$TMP/t45_on_$at.log" 2>&1 ) &
done
wait
state45=$(grep '^state: ' "$TMP/t45.log")
in_use45=$(num "$TMP/t45.log" 'in use zone +([0-9]+) \(standing\)')
horses45=$(num "$TMP/t45.log" 'standing\), +([0-9]+) horses and')
carts45=$(num "$TMP/t45.log" 'horses and +([0-9]+) carts on its ground')
gone45=$(rep "$TMP/t45.log" | grep -c 'ordered removed: none;.*it was gone on day')
left45=$(num "$TMP/t45.log" 'as it went +([0-9]+) blocks of it still stood')
over45=$(num "$TMP/t45.log" 'and +([0-9]+) blocks of timber, plank, thatch or daub')
on_a=$(grep '^state: ' "$TMP/t45_on_3.25.log")
on_b=$(grep '^state: ' "$TMP/t45_on_6.125.log")
said45="beside a path at 45 degrees, the second stable across the path: at the end the stable in use is zone ${in_use45:-?} with ${horses45:-?} horses and ${carts45:-?} carts on its ground, the first $([ "$gone45" = 1 ] && echo 'is gone' || echo 'is not gone'), ${left45:-?} blocks of it standing and ${over45:-?} of what a stable is built of over its ground, $(grep -c 'has died' "$TMP/t45.log") dead; saved with the second half built and with the first coming down and run on: $([ -n "$state45" ] && [ "$on_a" = "$state45" ] && echo "the straight run's state" || echo 'NOT its state'), $([ -n "$state45" ] && [ "$on_b" = "$state45" ] && echo "the straight run's state" || echo 'NOT its state')"
if [ -z "$state45" ] || [ "$in_use45" != 4 ] || [ "$horses45" != 2 ] || [ "$carts45" != 2 ] || [ "$gone45" != 1 ] || [ "${left45:-1}" != 0 ] \
   || [ "${over45:-1}" != 0 ] || grep -q 'has died' "$TMP/t45.log" || [ "$on_a" != "$state45" ] || [ "$on_b" != "$state45" ]; then
  echo "FAIL: $said45"
  FAIL=1
else
  echo "$said45"
fi

for part in building moving razing; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has this part at no three minutes: $part"
    FAIL=1
  fi
done
while read -r part at doing; do
  ( left=$(awk -v e=$END -v a=$at 'BEGIN { printf "%.6f", e - a }')
    # (the orders still to come, counted from the load)
    more=$(awk -v a=$at -v e=$EARLY -v g=$GO -v z=$FIRST 'BEGIN { h = a * 24
      if (e > h) printf "--later %.4f remove-stockpile %d ", e - h, z
      if (g > h) printf "--later %.4f remove-stockpile %d ", g - h, z }')
    tools/played_before.sh $at --log-hours 24 --later $PUT stable-box $SPOT --later $EARLY remove-stockpile $FIRST \
        --later $GO remove-stockpile $FIRST $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $more $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
    got=$(grep '^state: ' "$TMP/on_$part.log")
    if [ -n "$got" ] && [ "$got" = "$state" ]; then
      echo "saved at $at days, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
    else
      echo "FAIL: saved at $at days, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $state" > "$TMP/r_$part"
    fi ) &
done < "$TMP/moments"
wait
for part in building moving razing; do
  [ -f "$TMP/r_$part" ] && cat "$TMP/r_$part"
  grep -q '^FAIL' "$TMP/r_$part" 2>/dev/null && FAIL=1
done
if [ -n "$KEEP" ]; then cp -r "$TMP" "$KEEP"; fi
rm -rf "$TMP"
exit $FAIL
