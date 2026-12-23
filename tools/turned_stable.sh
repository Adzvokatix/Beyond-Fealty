#!/bin/bash
# A stable beside a path at 45 degrees (John, 2026-11-27: "we need to get the stable zone to the 45
# degree placement as well like the other zones currently it's blocked"; Castle.Colony.Set_Stable_Turn,
# on by default; --no-stable-turn refuses it there, as before, and this script then fails).  The band of thirteen of tools/turned_streets.sh with its two paths at 45 degrees, on the
# flat south-west of the reference stake and on the rising ground north-west of it, a stable put down
# against each at the founding, six days each:
#   on the flat, north-west of the path and south-east of it; on the rising ground, south-west of it.
# Each fails unless the stable stands by then with both horses and both carts in it (the carts drawn into
# its yard with their beds aslant along it, none turning more than 12 degrees in a step while in tow),
# both horses in their stalls at a midnight, straw eaten from its trough, thirteen living and nobody
# said to be starving; and
# (colony_run --stable-stats) if anybody or a horse was in a wall of its building as it is drawn, if a
# block column of its ground is off its level, if its fence is in more than one piece side to side,
# if a column where its building's blocks stand (or a block round) is not the zone's, in the yard or on
# the fence, or if a fence, trough or bed column lies where a wall of it stands.
# The rising path's other side (north-east) is tried and what it does is said: the ground there does
# not take the building (something stands where it is to be), so a refusal is what is expected; it
# fails only if a stable is put down there and does not stand as the others must.
# Then the first of them saved half built (12 h), as its horses are led out of the shafts of the carts just
# set down aslant in its yard (14 h), and at night with the horses in their stalls (40.5 h),
# each loaded and run on to the sixth day: the straight run's state.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/turned_stable.sh        (about a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TURN=
TMP=$(mktemp -d)
BAND="--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --camp 1172 1082 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --stockpile 1180 1075 1190 1065 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
FLAT="--path 1176 1076 1146 1046"
RISE="--path 1166 1090 1136 1120"
site() {  # NAME MUST(1: it has to be put down; 0: it may be refused) OPTIONS...
  local name=$1 must=$2; shift 2
  local L="$TMP/$name.log"
  $BIN/colony_run $BAND "$@" $TURN --days 6 --log-hours 6 --who --box-stats --stable-stats > "$L" 2>&1
  local put last stats starving living horses carts towturn stalls eaten wall horse off pieces stand clash mapf
  put=$(grep -m1 '^stable ' "$L")
  if [ "$must" = 0 ] && echo "$put" | grep -q '^stable refused'; then
    echo "$name: not put down, as expected there ($(echo "$put" | cut -c1-110)); $(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')"
    return
  fi
  last=$(grep '^the stable: ' "$L" | tail -n 1)
  stats=$(grep '^the stable beside a path at 45 degrees: ' "$L" | tail -n 1)
  starving=$(grep -c 'starving\|has died' "$L")
  living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
  horses=$(echo "$last" | grep -o '[0-9]* horses in it' | grep -o '^[0-9]*')
  carts=$(echo "$last" | grep -o '[0-9]* carts' | head -n 1 | grep -o '^[0-9]*')
  towturn=$(echo "$last" | sed -n 's/.*a cart in tow turned at most \([0-9.]*\) degrees.*/\1/p')
  stalls=$(grep -c '(2 in its stalls)' "$L")
  eaten=$(echo "$last" | grep -o '[0-9]* eaten' | grep -o '^[0-9]*')
  wall=$(echo "$stats" | sed -n 's/.*serf-seconds \([0-9]*\), horse-seconds.*/\1/p')
  horse=$(echo "$stats" | sed -n 's/.*horse-seconds \([0-9]*\);.*/\1/p')
  off=$(echo "$stats" | sed -n 's/.* block columns, \([0-9]*\) off its level.*/\1/p')
  pieces=$(echo "$stats" | sed -n 's/.* block columns in \([0-9]*\) piece(s).*/\1/p')
  stand=$(echo "$stats" | sed -n 's/.* block columns, \([0-9]*\) of them not the zone.*/\1/p')
  clash=$(echo "$stats" | sed -n 's/.*; \([0-9]*\) fence, trough or bed columns where a wall.*/\1/p')
  mapf=$(echo "$stats" | sed -n 's/.*; \([0-9]*\) fence columns in a cell the walking map.*/\1/p')
  if echo "$put" | grep -q '^stable put down' && echo "$last" | grep -q 'its building and its pen stand' \
     && [ "$starving" = 0 ] && [ "$living" = "13 living" ] && [ "${horses:-0}" = 2 ] && [ "${carts:-0}" = 2 ] \
     && awk -v t="${towturn:-999}" 'BEGIN { exit !(t < 12.0) }' && [ "$stalls" -ge 1 ] \
     && [ "${eaten:-0}" -ge 1 ] && [ "$wall" = 0 ] && [ "$horse" = 0 ] && [ "$off" = 0 ] && [ "$pieces" = 1 ] \
     && [ "$stand" = 0 ] && [ "$clash" = 0 ] && [ "$mapf" = 0 ]; then
    echo "$name: the stable stands ($(echo "$last" | grep -o '([0-9]* blocks)')), both horses and both carts in it (a cart in tow turned ${towturn} degrees at most in a step), both horses in their stalls at $stalls midnights, $eaten sheaves eaten, thirteen living, nobody said to be starving; nobody and no horse in a wall of its building as drawn, its ground all at its level, its fence in one piece, nothing but the zone's ground where its building's blocks stand"
  else
    echo "FAIL: $name: $(echo "$put" | cut -c1-90); $(echo "$last" | cut -c1-60); $starving lines of someone starving or dead, $living, ${horses:-0} horses in it, $stalls lines with both in their stalls, ${eaten:-0} sheaves eaten; in a wall as drawn ${wall:-?} serf-seconds and ${horse:-?} horse-seconds, ${off:-?} columns off level, its fence in ${pieces:-?} pieces, ${stand:-?} standing columns off the zone's ground, ${clash:-?} columns under a wall, ${mapf:-?} fence columns in the map's box"
    touch "$TMP/failed"            # (each site runs in a shell of its own)
  fi
}
site "on the flat, north-west of a path at 45 degrees" 1 $FLAT --stable-box 1156.2 1065.8 1 &
site "on the flat, south-east of it" 1 $FLAT --stable-box 1165.8 1056.2 5 &
site "on rising ground, south-west of a path at 45 degrees" 1 $RISE --stable-box 1146.2 1100.2 3 &
site "on rising ground, north-east of it" 0 $RISE --stable-box 1155.8 1109.8 7 &
# saved half built, as its horses are led out of the shafts of the carts just set down aslant in its yard,
# and at night, and run on (a save on a multiple of thirty colony seconds: 24, 28 and 81 of a day's 48)
SITE="$FLAT --stable-box 1156.2 1065.8 1"
$BIN/colony_run $BAND $SITE $TURN --days 6 --log-hours 24 > "$TMP/straight.log" 2>&1 &
for at in 0.5 0.5833333 1.6875; do
  ( $BIN/colony_run $BAND $SITE $TURN --days $at --log-hours 24 --save "$TMP/half_$at.castle" > "$TMP/save_$at.log" 2>&1
    $BIN/colony_run --seed 1 --load "$TMP/half_$at.castle" --days $(echo "6 - $at" | bc) --log-hours 24 > "$TMP/on_$at.log" 2>&1 ) &
done
wait
for at in 0.5 0.5833333 1.6875; do
  was=$(grep '^the stable: ' "$TMP/save_$at.log" | tail -n 1 | sed 's/;.*//' | cut -c1-90)
  if [ -n "$(grep '^state: ' "$TMP/straight.log")" ] && [ "$(grep '^state: ' "$TMP/on_$at.log")" = "$(grep '^state: ' "$TMP/straight.log")" ]; then
    echo "saved at $at days ($was) and run on to the sixth day: the straight run's state"
  else
    echo "FAIL: saved at $at days ($was), it does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/on_$at.log" | head -n 1 | cut -c1-100)"
    touch "$TMP/failed"
  fi
done
FAIL=0
[ -e "$TMP/failed" ] && FAIL=1
rm -rf "$TMP"
exit $FAIL
