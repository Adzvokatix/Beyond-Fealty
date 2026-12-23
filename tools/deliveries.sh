#!/bin/bash
# Taking goods out: a stockhand's cart delivers to a hovel being built (his design of 2026-11-28, its fifth
# step, "one of the stockhands will use a cart to load and deliver resources to build sites from the
# stockyard"; his "Go" of 2026-11-29; Castle.Colony.Set_Deliveries, on by default; --no-deliveries: none),
# and turns about at the end of the path (his words that evening, "just have the cart turn around at the end
# of the path"; Castle.Colony.Set_End_Turns; --no-end-turns: as before), or, since his words of 2026-11-30
# ("just have then unhook the cart and the horse and just turn them around"), by hand where it stands, the horse
# out of the shafts (Castle.Colony.Set_Hand_Turns; --no-hand-turns: at the end of the path, as before), or where
# there is no room for that a little on along the path where there is (the first delivery's door, at the steep
# foot of the second line's path: a metre on).  (The builders there helping to unload, built on 2026-12-01 and
# put off that afternoon, was taken out of the code on his "just remove it" of 2026-12-04: the stockhand unloads
# alone.)
# In the game as it is played the hovels are all built before the storehouse stands, and there is nothing to
# deliver to: here the player pulls a second housing line on the thirty-seventh morning, joined to the
# first (tools/played_before.sh, --later 408 housing-pull 1284 1058 1318 1058 2), 23 days, to the morning of the
# forty-third.
# It fails unless the stockhand set out on three deliveries at the least and put twelve loads or more down at
# hovels' doors, turned horse and cart about by hand once at the least, drawn on to room for it once at the
# least, never at a path's end nor where they stood, a cart swung round by hand never had its bed or its
# shafts over ground a cart does not go over, a cart in tow
# turned no more than 30 degrees in a step, its bed or its horse never lay over the stable's pen or building,
# and thirteen live (a line of somebody starving is said, not held: the band's hunger is not his concern
# now); unless with --no-deliveries there is no delivery; unless with --no-hand-turns a delivery ends turned
# about at a path's end (as before), and with that and --no-end-turns turned about where it stood (what both
# rules are for); unless with two stockhands (a third porter), 41 days, the second line's three hovels stand
# at the end and thirteen live (found 2026-12-01: the carpenter, counted among the builders, held every
# forester off them; Castle.Colony.Set_Carpenter_Aside; --no-carpenter-aside: counted, as before, said beside
# it and not held).
# Then the straight run saved at the first half hour at which its log has the stockhand at each part of a
# delivery (to the storehouse to load, loading there, to the hovel, unloading at it, turning horse and cart
# about by hand), each loaded and run on to the end: the straight run's state.
# **A part the run does not come to on a half hour is looked for in the same game with its second line pulled
# an hour or more later** (since the afternoon of 2026-12-12).  A save must be taken on a half hour (the
# runner's rebuilds of its edited ground: CLAUDE.md, "Measuring"), the cart goes out three times in these 23
# days, and a cart is unloaded at a hovel in a quarter of an hour: whether a half hour falls in an unloading
# went by the minute the cart came, and every rule that moved the game's course moved it (with the path
# before a door cut to one row, Set_Stair_Landing, the cart was unloaded at 18.53 and 20.45 days, a quarter
# hour off each time).  So the line is pulled at each of the eight hours after 408 too, and a part is saved
# in the first of those games that has the stockhand at it on a half hour, and run on to that game's own
# state.  It fails if none of the nine has such a half hour for a part.
#   tools/deliveries.sh        (about four minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=23.0
MORE="--later 408 housing-pull 1284 1058 1318 1058 2"
FAIL=0
# (the cart's four runs are made with --no-rely-build, since 2026-12-08: what a cart is not worth is then
# carried to the door by hand as soon as it lies in the stockyard, fewer cartloads gather, and these runs
# are here to show the cart: three trips with that rule against six.  The two-stockhand runs below have it on.)
CART=--no-rely-build
tools/played_before.sh $END --store-stats --log-hours 0.5 $MORE $CART $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh $END --store-stats $MORE $CART --no-deliveries $EXTRA > "$TMP/none.log" 2>&1 &
tools/played_before.sh $END --store-stats $MORE $CART --no-hand-turns $EXTRA > "$TMP/nohand.log" 2>&1 &
tools/played_before.sh $END --store-stats $MORE $CART --no-hand-turns --no-end-turns $EXTRA > "$TMP/noturn.log" 2>&1 &
tools/played_before.sh 41 $MORE --gatherers 3 --porters 3 $EXTRA > "$TMP/two.log" 2>&1 &
tools/played_before.sh 41 $MORE --gatherers 3 --porters 3 --no-carpenter-aside $EXTRA > "$TMP/two_counted.log" 2>&1 &
wait
field() { grep "^$2" "$1" | tail -n 1 | sed -E "s/.*$3.*/\\1/"; }
trips=$(field "$TMP/with.log" 'deliveries:' 'set out on ([0-9]+) trips')
loads=$(field "$TMP/with.log" 'deliveries:' ' ([0-9]+) loads put down')
ends=$(field "$TMP/with.log" 'carts in tow:' "by a way of a cart's own ([0-9]+) times$")
hands=$(field "$TMP/with.log" 'turned about by hand:' 'where they stood ([0-9]+) times, no room')
noroom=$(field "$TMP/with.log" 'turned about by hand:' 'no room for it ([0-9]+) times')
over=$(field "$TMP/with.log" 'turned about by hand:' 'does not go over for ([0-9]+) s')
ahead=$(field "$TMP/with.log" 'turned about by hand:' 'to where there was room ([0-9]+) times')
spot=$(field "$TMP/with.log" 'carts in tow:' 'turned about where they stood ([0-9]+) times')
turn=$(field "$TMP/with.log" 'carts in tow:' 'turned at most ([0-9]+) degrees')
bed=$(field "$TMP/with.log" 'carts in tow:' 'its bed or its horse over one for ([0-9]+) s')
living=$(grep '^food:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*: +([0-9]+) living.*/\1/')
starving=$(grep -c 'starving' "$TMP/with.log")
died=$(grep -c 'has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
said="deliveries, $END days with a second housing line on the thirty-seventh morning: ${trips:-?} trips, ${loads:-?} loads put down at hovels' doors; horse and cart turned about by hand ${hands:-?} times (no room where they stood ${noroom:-?} times, drawn on to room ${ahead:-?}), at a path's end ${ends:-?}, where they stood ${spot:-?}; swung round by hand over ground a cart does not go over ${over:-?} s; a cart in tow turned ${turn:-?} degrees at most in a step; a bed or a horse over the stable's pen ${bed:-?} s; ${living:-?} living ($starving lines of starving)"
if [ -z "$state" ] || [ "${trips:-0}" -lt 3 ] || [ "${loads:-0}" -lt 12 ] || [ "${hands:-0}" -lt 1 ] || [ "${spot:-1}" != 0 ] \
   || [ "${ahead:-0}" -lt 1 ] || [ "${ends:-1}" != 0 ] \
   || [ "${over:-1}" != 0 ] || [ "${turn:-999}" -gt 30 ] || [ "${bed:-1}" != 0 ] || [ "$living" != 13 ] || [ "$died" != 0 ]; then
  echo "FAIL: $said"
  FAIL=1
else
  echo "$said"
fi
trips0=$(field "$TMP/none.log" 'deliveries:' 'set out on ([0-9]+) trips')
said0="with --no-deliveries ${trips0:-?} trips to deliver"
if [ "${trips0:-1}" != 0 ]; then
  echo "FAIL: $said0"
  FAIL=1
else
  echo "$said0"
fi
tripsh=$(field "$TMP/nohand.log" 'deliveries:' 'set out on ([0-9]+) trips')
endsh=$(field "$TMP/nohand.log" 'carts in tow:' "by a way of a cart's own ([0-9]+) times$")
handsh=$(field "$TMP/nohand.log" 'turned about by hand:' 'where they stood ([0-9]+) times, no room')
saidh="with --no-hand-turns ${tripsh:-?} trips to deliver, turned about at a path's end ${endsh:-?} times, by hand ${handsh:-?}"
if [ "${endsh:-0}" = 0 ] || [ "${handsh:-1}" != 0 ]; then
  echo "FAIL: $saidh"
  FAIL=1
else
  echo "$saidh"
fi
tripsn=$(field "$TMP/noturn.log" 'deliveries:' 'set out on ([0-9]+) trips')
spotn=$(field "$TMP/noturn.log" 'carts in tow:' 'turned about where they stood ([0-9]+) times')
saidn="with --no-hand-turns --no-end-turns ${tripsn:-?} trips to deliver, turned about where they stood ${spotn:-?} times"
if [ "${spotn:-0}" = 0 ]; then
  echo "FAIL: $saidn"
  FAIL=1
else
  echo "$saidn"
fi
standing() { grep '^housing:' "$1" | tail -n 1 | sed -E 's/^housing: ([0-9]+) standing.*/\1/'; }
stood2=$(standing "$TMP/two.log"); stood2c=$(standing "$TMP/two_counted.log")
living2=$(grep '^food:' "$TMP/two.log" | tail -n 1 | sed -E 's/.*: +([0-9]+) living.*/\1/')
said2="with two stockhands, 41 days: ${stood2:-?} hovels standing at the end, ${living2:-?} living (with --no-carpenter-aside ${stood2c:-?})"
if [ "${stood2:-0}" != 11 ] || [ "$living2" != 13 ]; then
  echo "FAIL: $said2"
  FAIL=1
else
  echo "$said2"
fi

# the parts of a delivery, each at the first half hour at which the log has the stockhand at it: in the run
# above, and for a part it has at no half hour, in the same game with its second line pulled later
hand=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockhands ([A-Za-z]+).*/\1/')
moments() {     # LOG: "part days doing" for each part the log has the stockhand at on one of its lines
  awk -v who="$hand" '
    /^food: day / { t = ($3 - 20) * 24 + $4 - 7 }
    $1 == "who:" && $2 == who "," {
      d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
      p = ""
      if (d ~ / to the storehouse, to load for a hovel$/) p = "toyard"
      else if (d ~ /^(taking a load from the storehouse for |loading .* at the storehouse for a hovel)/) p = "loading"
      else if (d ~ / to a hovel being built$/) p = "tohovel"
      else if (d ~ /^(unloading .* at a hovel|carrying .* to a hovel)$/) p = "athovel"
      else if (d ~ /(to turn it about|about by hand|turned about)$/) p = "handturn"
      if (p != "" && !(p in at)) { at[p] = t; what[p] = d }
    }
    END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$1" | sort
}
moments "$TMP/with.log" > "$TMP/m_408"
cp "$TMP/with.log" "$TMP/pull_408.log"
short=0
for part in toyard loading tohovel athovel handturn; do
  grep -q "^$part " "$TMP/m_408" || short=1
done
if [ $short = 1 ]; then
  for h in 409 410 411 412 413 414 415 416; do
    tools/played_before.sh $END --store-stats --log-hours 0.5 --later $h housing-pull 1284 1058 1318 1058 2 $CART $EXTRA > "$TMP/pull_$h.log" 2>&1 &
  done
  wait
  for h in 409 410 411 412 413 414 415 416; do
    moments "$TMP/pull_$h.log" > "$TMP/m_$h"
  done
fi
: > "$TMP/moments"                 # "part days pull doing"
for part in toyard loading tohovel athovel handturn; do
  found=0
  for h in 408 409 410 411 412 413 414 415 416; do
    if [ -f "$TMP/m_$h" ] && grep -q "^$part " "$TMP/m_$h" && [ -n "$(grep '^state: ' "$TMP/pull_$h.log")" ]; then
      grep "^$part " "$TMP/m_$h" | head -n 1 | sed -E "s/^([a-z]+) ([0-9.]+) /\1 \2 $h /" >> "$TMP/moments"
      found=1
      break
    fi
  done
  if [ $found = 0 ]; then
    echo "FAIL: no log of the nine (the second line pulled at hours 408 to 416) has $hand at a half hour of this part of a delivery: $part"
    FAIL=1
  fi
done
while read -r part at pull doing; do
  ( left=$(awk -v e=$END -v a=$at 'BEGIN { printf "%.6f", e - a }')
    want=$(grep '^state: ' "$TMP/pull_$pull.log")
    tools/played_before.sh $at --log-hours 24 --later $pull housing-pull 1284 1058 1318 1058 2 $CART $EXTRA --save "$TMP/s_$part.castle" > "$TMP/s_$part.log" 2>&1 \
      && "$BIN/colony_run" --seed 1 --load "$TMP/s_$part.castle" --days "$left" --log-hours 24 $CART $HELD $EXTRA > "$TMP/on_$part.log" 2>&1
    got=$(grep '^state: ' "$TMP/on_$part.log")
    said="saved at $at days$([ "$pull" != 408 ] && echo " (the second line pulled at hour $pull: the run of hour 408 has no half hour of it)")"
    if [ -n "$got" ] && [ "$got" = "$want" ]; then
      echo "$said, $doing, and run on to the end: the straight run's state" > "$TMP/r_$part"
    else
      echo "FAIL: $said, $doing, and run on: $(grep 'load failed\|^state: \|raised' "$TMP/on_$part.log" | head -n 1 | cut -c1-100) for $want" > "$TMP/r_$part"
    fi ) &
done < "$TMP/moments"
wait
for part in toyard loading tohovel athovel handturn; do
  if [ -f "$TMP/r_$part" ]; then
    cat "$TMP/r_$part"
    grep -q '^FAIL' "$TMP/r_$part" && FAIL=1
  fi
done
rm -rf "$TMP"
exit $FAIL
