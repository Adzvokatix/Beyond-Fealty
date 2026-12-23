#!/bin/bash
# A stockhand's cart (John, 2026-11-28: "there are two stockhands that help the stockman at the
# storehouse ... and use the carts to transfer resources from the stockpiles to the storehouse",
# "stockhands unload their carts in the staging area too"; Castle.Colony.Set_Haul_Carts, on by
# default; --no-haul-carts: by hand alone).  The game as it is played (tools/played_before.sh: a
# stockpile, the stockyard and the stable put down whole, two porters, so a stockman and one
# stockhand), 23.75 days, to one in the morning of its twenty-fourth night.
# It fails unless the stockhand went out with a cart three times at the least and brought twelve
# loads or more to the staging by it, a cart in tow turned no more than 30 degrees in a step, both
# horses and both carts are in the stable at the end, thirteen are living and nobody was said to be
# starving; unless the same run with --no-haul-carts makes no trip (what it carries off the
# stockpile by hand is said, not held: by hand a load is taken only when there is nothing to sort);
# and unless the same run with a third porter (so two stockhands, a cart each) takes both carts
# out, keeps thirteen living, and never has two carts standing at one place to be loaded or
# unloaded at once (the colony's own count, the staging line's "stood together").
# Horse and cart go by a way of a cart's own (his answer of 2026-11-29: the horse walked round the cart as
# they turned about on the spot, and a cart in tow swung 59 degrees in a step; Castle.Colony.Set_Cart_Ways):
# never turned about where they stand, a way of a cart's own found for every leg; with --no-cart-ways
# they are turned about where they stand (what the count is for).
# A cart in tow never stands in the stable's pen or building (his answer of 2026-11-29: the kit cart
# had been drawn into the pen and turned about there on its way out of the yard, 30 colony seconds of
# the played game's 41 days; Castle.Colony.Set_Clear_Of_Pen, the runner's "carts in tow" line); the
# same run with --no-clear-of-pen must have one there (what the count is for), and with --no-cart-ways too:
# a cart's own way keeps it out of the pen as well, and with that rule on the count stays at nought with
# the first cut alone.
# (That run holds the band's eating ahead of hunger off too, since 2026-12-01: with it on, the run's carts never
# stood in the pen, 0 s, and it showed nothing of what the count is for.  Why, traced 2026-12-04 (a probe of
# each setting out, 18 days): with those two rules off the kit cart goes into the pen only when it sets out
# from the yard's stand at 1229 1058.25 left facing west, the pen before it: twice without eating ahead; with
# it the cart was never left so (at 1230.25 1060.5 facing east, or 1229 1060.5 facing north), the stockhand's
# rounds and its homecomings being other ones.  In 41 days with it, 0 s too.)
# Nor its bed or its horse over the pen or the building (the same answer: a cart in tow goes where its
# leader went, its back swinging out round a turn; the two carts' first way into the stable's yard took a
# bed half a metre over the corner of its building; Castle.Colony.Set_Bed_Clear, the runner's "carts in
# tow" line, "its bed or its horse over one"); with --no-bed-clear some.
# The stockhands' rounds with the horses (his words of 2026-11-28, "they will get them in the morning and put
# them away at night"; Castle.Colony.Set_Horse_Rounds): a stockhand puts a horse away and gets one out at
# least once each, and with --no-horse-rounds never (the horses go by themselves, as before).
# A cart takes sixteen loads (his words of 2026-12-09, "The cart will take 16 loads at a time";
# Castle.Colony.Set_Cart_Sixteen, the runner's "a cart's load" line): some cart held more than eight at
# once and none more than sixteen; with --no-cart-sixteen none more than eight (and some: the count must
# go on seeing a cart loaded).
# (A quarter hour since 2026-12-07: going for the horse is a part of minutes, and when the stockman and the
# stockhands began bringing the camp's goods, Castle.Colony.Set_Rely, the trips fell at other minutes and no
# half hour of the log had the stockhand at it: with the log by the half hour every part failed for want of
# the first.  By the quarter hour it is there with the rule and without.)
# **A save is taken on a half hour only** (since the afternoon of 2026-12-12).  The runner rebuilds its
# edited ground every thirty colony seconds, half an hour of the game's clock, counted from the start of a
# run: a save taken between two rebuilds loads into a run that knows of its edited ground sooner than the
# straight run does, and the two part (the runner says so as it saves; CLAUDE.md, "Measuring").  The parts
# were found by the quarter hour and saved there, the hour read from a line that gives it to a tenth: five of
# the ten moments were eighteen colony seconds off a rebuild, and held only while no ground that mattered was
# moved in those seconds.  With the path before a door cut to one row (Set_Stair_Landing) the five no longer
# ran on to the straight run's state; the same game saved on the six rebuilds round them did.  So: found by
# the quarter hour as before (the first part, going for the horse, is seldom on a half hour, and nothing
# counts before it), and each part saved at the first HALF hour the log has the stockhand at it.
# Then the straight run saved at the first half hour after its first trip at which its log has the
# stockhand at each part of a trip (going for the horse, backing it into the shafts, on the way to
# the stockpile, loading there, on the way to the staging, unloading there, on the way home, the horse
# led out of the shafts; since 2026-11-29 a cart is not turned about where it stands, and the turn's half
# hour is not looked for; and of a horse's round, put away and got out), each loaded and run on to the end: the
# straight run's state.  It fails if its log has no such quarter hour for a part (the run no longer
# comes to it, and what this script saves must be looked at again).
#   tools/cart_hauls.sh        (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
# (the rules the game as it was played holds off that no save keeps: said again wherever a save of it is loaded)
HELD=$(tools/played_before.sh --held)
export BIN=${BIN:-./bin}
TMP=$(mktemp -d)
END=23.75
FAIL=0
tools/played_before.sh $END --store-stats --log-hours 0.25 $EXTRA > "$TMP/with.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-haul-carts $EXTRA > "$TMP/without.log" 2>&1 &
tools/played_before.sh $END --store-stats --gatherers 3 --porters 3 $EXTRA > "$TMP/two.log" 2>&1 &
# (and since 2026-12-06 with --no-stable-walls too: the game in which that fault was found; with the
# stable's banks walled the same run has no cart in the pen, the hours being others; and since the afternoon
# of 2026-12-12 with --no-stair-landing, for the same reason: the path before a door cut to one row, no cart
# stands in the pen in this run either)
tools/played_before.sh $END --store-stats --no-clear-of-pen --no-cart-ways --no-eat-ahead --no-stable-walls --no-stair-landing $EXTRA > "$TMP/pen.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-cart-ways $EXTRA > "$TMP/spot.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-horse-rounds $EXTRA > "$TMP/rounds0.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-bed-clear $EXTRA > "$TMP/bed0.log" 2>&1 &
tools/played_before.sh $END --store-stats --no-cart-sixteen $EXTRA > "$TMP/eight.log" 2>&1 &
wait
num() { grep '^staging:' "$1" | sed -E "s/.*$2.*/\1/"; }
trips=$(num "$TMP/with.log" 'and on ([0-9]+) trips with a cart')
loads=$(num "$TMP/with.log" 'which took ([0-9]+) loads')
turn=$(grep '^the stable:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*a cart in tow turned at most ([0-9.]+) degrees.*/\1/')
home=$(grep '^the stable:' "$TMP/with.log" | tail -n 1 | grep -c '2 horses in it[^;]*, 2 carts')
living=$(grep '^food:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*: +([0-9]+) living.*/\1/')
starving=$(grep -c 'starving\|has died' "$TMP/with.log")
state=$(grep '^state: ' "$TMP/with.log")
trips0=$(num "$TMP/without.log" 'and on ([0-9]+) trips with a cart')
hand0=$(num "$TMP/without.log" 'the stockhands set out for ([0-9]+) loads off stockpiles by hand')
said="a stockhand's cart, $END days: ${trips:-?} trips, ${loads:-?} loads brought to the staging by it; a cart in tow turned ${turn:-?} degrees at most in a step; ${living:-?} living; with --no-haul-carts ${trips0:-?} trips and ${hand0:-?} loads set out for by hand"
if [ -z "$state" ] || [ "${trips:-0}" -lt 3 ] || [ "${loads:-0}" -lt 12 ] || [ "$home" != 1 ] || [ "$living" != 13 ] || [ "$starving" != 0 ] \
   || [ "${trips0:-1}" != 0 ] || ! awk -v t="${turn:-999}" 'BEGIN { exit !(t <= 30.0) }'; then
  echo "FAIL: $said (both horses and both carts in the stable at the end: $home; lines of starving or dying: $starving)"
  FAIL=1
else
  echo "$said; both horses and both carts in the stable at the end"
fi

# a cart in tow in the stable's pen or building: never; with the rule cut, some time
inpen=$(grep '^carts in tow:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*pen or building for ([0-9]+) s.*/\1/')
inpen0=$(grep '^carts in tow:' "$TMP/pen.log" | tail -n 1 | sed -E 's/.*pen or building for ([0-9]+) s.*/\1/')
saidp="a cart in tow stood in the stable's pen or building ${inpen:-?} s; with --no-clear-of-pen --no-cart-ways ${inpen0:-?} s"
if [ "${inpen:-1}" != 0 ] || [ "${inpen0:-0}" = 0 ]; then
  echo "FAIL: $saidp"
  FAIL=1
else
  echo "$saidp"
fi

# a cart's bed or its horse over the stable's pen or building: never; with the rule cut, some time
bed=$(grep '^carts in tow:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*its bed or its horse over one for ([0-9]+) s.*/\1/')
bed0=$(grep '^carts in tow:' "$TMP/bed0.log" | tail -n 1 | sed -E 's/.*its bed or its horse over one for ([0-9]+) s.*/\1/')
saidb="a cart's bed or its horse lay over the stable's pen or building ${bed:-?} s; with --no-bed-clear ${bed0:-?} s"
if [ "${bed:-1}" != 0 ] || [ "${bed0:-0}" = 0 ]; then
  echo "FAIL: $saidb"
  FAIL=1
else
  echo "$saidb"
fi

# turned about where they stood: never; a leg with no way of a cart's own: none; with the rule cut, turned about
spot=$(grep '^carts in tow:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*turned about where they stood ([0-9]+) times.*/\1/')
noway=$(grep '^carts in tow:' "$TMP/with.log" | tail -n 1 | sed -E 's/.*none found ([0-9]+) times.*/\1/')
ways=$(grep '^carts in tow:' "$TMP/with.log" | tail -n 1 | sed -E "s/.*by a way of a cart's own ([0-9]+) times, none found.*/\1/")
spot0=$(grep '^carts in tow:' "$TMP/spot.log" | tail -n 1 | sed -E 's/.*turned about where they stood ([0-9]+) times.*/\1/')
saidw="horse and cart went by a way of a cart's own ${ways:-?} times, none found ${noway:-?} times, turned about where they stood ${spot:-?} times; with --no-cart-ways ${spot0:-?} times"
if [ "${spot:-1}" != 0 ] || [ "${noway:-1}" != 0 ] || [ "${spot0:-0}" = 0 ]; then
  echo "FAIL: $saidw"
  FAIL=1
else
  echo "$saidw"
fi

# the horses' rounds: put away and got out by a stockhand; with the rule cut, neither
away=$(grep "^the horses' rounds:" "$TMP/with.log" | tail -n 1 | sed -E 's/.*put away by a stockhand ([0-9]+) times.*/\1/')
out=$(grep "^the horses' rounds:" "$TMP/with.log" | tail -n 1 | sed -E 's/.*got out ([0-9]+) times.*/\1/')
selves=$(grep "^the horses' rounds:" "$TMP/with.log" | tail -n 1 | sed -E 's/.*while there was a stockhand ([0-9]+) times.*/\1/')
away0=$(grep "^the horses' rounds:" "$TMP/rounds0.log" | tail -n 1 | sed -E 's/.*put away by a stockhand ([0-9]+) times.*/\1/')
out0=$(grep "^the horses' rounds:" "$TMP/rounds0.log" | tail -n 1 | sed -E 's/.*got out ([0-9]+) times.*/\1/')
saidr="the horses put away by a stockhand ${away:-?} times, got out ${out:-?} times, by themselves ${selves:-?} times; with --no-horse-rounds ${away0:-?} and ${out0:-?}"
if [ "${away:-0}" = 0 ] || [ "${out:-0}" = 0 ] || [ "${away0:-1}" != 0 ] || [ "${out0:-1}" != 0 ]; then
  echo "FAIL: $saidr"
  FAIL=1
else
  echo "$saidr"
fi

# a cart takes sixteen loads: more than eight on one at some time, never more than sixteen; with the rule cut, eight
most=$(grep "^a cart's load:" "$TMP/with.log" | tail -n 1 | sed -E "s/^a cart's load: ([0-9]+) loads.*/\1/")
most0=$(grep "^a cart's load:" "$TMP/eight.log" | tail -n 1 | sed -E "s/^a cart's load: ([0-9]+) loads.*/\1/")
saidm="a cart held ${most:-?} loads at the most; with --no-cart-sixteen ${most0:-?}"
if [ "${most:-0}" -le 8 ] || [ "${most:-99}" -gt 16 ] || [ "${most0:-0}" -lt 1 ] || [ "${most0:-99}" -gt 8 ]; then
  echo "FAIL: $saidm"
  FAIL=1
else
  echo "$saidm"
fi

# two stockhands: who they are, the trips, and the time two carts stood together where they load or unload
hands2=$(grep '^storehouse: ' "$TMP/two.log" | tail -n 1 | sed -E 's/.*; stockhands ([^;]*);.*/\1/')
trips2=$(num "$TMP/two.log" 'and on ([0-9]+) trips with a cart')
together=$(num "$TMP/two.log" 'two carts stood together at one place for ([0-9]+) s')
living2=$(grep '^food:' "$TMP/two.log" | tail -n 1 | sed -E 's/.*: +([0-9]+) living.*/\1/')
starving2=$(grep -c 'starving\|has died' "$TMP/two.log")
said2="with a third porter: stockhands ${hands2:-?}; ${trips2:-?} trips with a cart; two carts stood together at one place for ${together:-?} s; ${living2:-?} living"
if [ "$(echo "$hands2" | grep -c ',')" != 1 ] || [ "${trips2:-0}" -lt 3 ] || [ "${together:-1}" != 0 ] || [ "$living2" != 13 ] || [ "$starving2" != 0 ]; then
  echo "FAIL: $said2 (lines of starving or dying: $starving2)"
  FAIL=1
else
  echo "$said2"
fi

# the parts of a trip, each at the first quarter hour after the first trip set out at which the log has the stockhand at it
hand=$(grep '^storehouse: ' "$TMP/with.log" | tail -n 1 | sed -E 's/.*; stockhands ([A-Za-z]+).*/\1/')
awk -v who="$hand" '
  # (the hour is printed to a tenth: a half hour reads .0 or .5, a quarter hour between them .3 or .8)
  /^food: day / { t = ($3 - 20) * 24 + $4 - 7; f = $4 - int($4); half = (f < 0.01 || (f > 0.49 && f < 0.51)) }
  $1 == "who:" && $2 == who "," {
    d = $0; sub(/.*fed: /, "", d); sub(/^hungry: /, "", d)
    if (d ~ /^going for a horse to take /) { out = 1 }
    if (!out) next
    p = ""
    if (d ~ /^going for a horse to take /) p = "horse"
    else if (d ~ /^(leading a horse to|backing a horse into the shafts of) /) p = "shafts"
    else if (d ~ / to a stockpile$/) p = "out"
    else if (d ~ /^(taking a load off the stockpile for|putting .* on) /) p = "loading"
    else if (d ~ /^leading a horse with .* to the storehouse.s staging$/) p = "on"
    else if (d ~ /^(unloading |taking .* to the staging$)/) p = "unloading"
    else if (d ~ /^turning .* about$/) p = "turning"
    else if (d ~ /^leading a horse with .* (home )?to the stable$/) p = "home"
    else if (d ~ /^leading a horse out of the shafts/) p = "unhitched"
    else if (d ~ /^(going for a horse to put it in its stall|leading a horse to its stall)$/) p = "away"
    else if (d ~ /^(going for a horse in its stall|waiting for a horse to come out of its stall|leading a horse out to the pen)$/) p = "outround"
    if (p != "" && half && !(p in at)) { at[p] = t; what[p] = d }
  }
  END { for (p in at) printf "%s %.6f %s\n", p, at[p] / 24.0, what[p] }' "$TMP/with.log" | sort > "$TMP/moments"
for part in horse shafts out loading on unloading home unhitched away outround; do
  if ! grep -q "^$part " "$TMP/moments"; then
    echo "FAIL: the straight run's log has $hand at no half hour of this part of a trip: $part"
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
for part in horse shafts out loading on unloading home unhitched away outround; do
  if [ -f "$TMP/r_$part" ]; then
    cat "$TMP/r_$part"
    grep -q '^FAIL' "$TMP/r_$part" && FAIL=1
  fi
done
rm -rf "$TMP"
exit $FAIL
