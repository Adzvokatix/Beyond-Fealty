#!/bin/bash
# A building at 45 degrees is built where it is drawn (John, 2026-12-06, of the call whether the colony
# itself should walk a builder to where the work is drawn: "build it"; Castle.Colony.Set_Build_Drawn, on
# by default; --no-build-drawn: by its blocks as they stand, whoever builds it drawn through its turn).
# Start with a square and stockyard at 45 degrees. Add the stable on the
# second morning. Carrying the scaffold pushed completion past 11 days
# and working within reach of each stance took just over 13 days.
# Check the roof at the eleventh midnight and both buildings at 14 days.
# All thirteen people must live, with no starvation or time spent in walls.
# With --no-build-drawn the counters must still detect builders drawn
# through a turn at both the stable and the storehouse.
# Check three independent saves during stable, frame and roof work.
# Resume each to the same end and compare the entire state. Also check the
# streets' hovels on rising ground saved half built (2.3125 days) and run on to the sixth day.
# (Hovels built so: tools/turned_streets.sh, which says how long anyone was in a wall of one as drawn
# while its walls went up.)
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/build_drawn.sh          (exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --later 24 stable-box 849.55 830.45 5 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
days=14
stops=(1.2083333 5.2083333 10.1041667)
for arm in on off; do
  $BIN/colony_run $BAND $([ $arm = off ] && echo --no-build-drawn) --days "$days" --log-hours 24 --who --drawn-stats --turn-stats --stable-stats --store-stats \
    > "$TMP/$arm.log" 2>&1 &
done
for at in "${stops[@]}"; do
  ( $BIN/colony_run $BAND --days $at --log-hours 24 --save "$TMP/half_$at.castle" > "$TMP/save_$at.log" 2>&1
    $BIN/colony_run --seed 1 --load "$TMP/half_$at.castle" --days $(echo "$days - $at" | bc) --log-hours 24 > "$TMP/on_$at.log" 2>&1 ) &
done
# (and a street of hovels at 45 degrees on rising ground, tools/turned_streets.sh's, saved with three of them
# half built, their frames, walls and a roof going up, and run on to its sixth day)
STREET="--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --camp 1172 1082 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --stockpile 1180 1075 1190 1065 --path 1166 1090 1136 1120 --housing 1162 1092 1138 1116 --housing 1164 1094 1140 1120 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
( $BIN/colony_run $STREET --days 6 --log-hours 24 > "$TMP/street.log" 2>&1 ) &
( $BIN/colony_run $STREET --days 2.3125 --log-hours 24 --turn-stats --save "$TMP/street.castle" > "$TMP/street_save.log" 2>&1
  $BIN/colony_run --seed 1 --load "$TMP/street.castle" --days 3.6875 --log-hours 24 > "$TMP/street_on.log" 2>&1 ) &
wait
FAIL=0
L="$TMP/on.log"; O="$TMP/off.log"
num() { echo "$1" | sed -n "s/.*$2\([0-9][0-9]*\).*/\1/p"; }
d=$(grep "^drawn through a building's turn" "$L" | tail -n 1)
house=$(num "$d" "a house's builder *"); stable=$(num "$d" "stable's building *"); swall=$(num "$d" "while it was built *")
od=$(grep "^drawn through a building's turn" "$O" | tail -n 1)
ohouse=$(num "$od" "a house's builder *"); ostable=$(num "$od" "stable's building *")
store=$(grep -c '^storehouse: on the stockyard, standing' "$L")
stands=$(grep '^the stable: ' "$L" | tail -n 1 | grep -c 'its building and its pen stand')
starving=$(grep -c 'starving\|has died' "$L")
living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
wall=$(grep 'the storehouse, drawn turned' "$L" | tail -n 1 | sed -n 's/.*in a wall as drawn *\([0-9]*\);.*/\1/p')
bwall=$(grep 'the storehouse, drawn turned' "$L" | tail -n 1 | sed -n 's/.*while its walls went up *\([0-9]*\) more.*/\1/p')
if [ "$store" -ge 1 ] && [ "$stands" = 1 ] && [ "$starving" = 0 ] && [ "$living" = "13 living" ] \
   && [ "$house" = 0 ] && [ "$stable" = 0 ] && [ "$swall" = 0 ] && [ "$wall" = 0 ] && [ "${bwall:-0}" = 0 ] \
   && [ "${ohouse:-0}" -gt 0 ] && [ "${ostable:-0}" -gt 0 ]; then
  echo "a storehouse and a stable at 45 degrees, $days days: both stand, thirteen living, nobody said to be starving; nobody drawn through a building's turn (built by their blocks as they stand: a house's builder $ohouse member-seconds, one at the stable's building $ostable); nobody in a wall of either as drawn, while it was built or after"
else
  echo "FAIL: a storehouse and a stable at 45 degrees: storehouse standing $store, stable $stands, $starving lines of someone starving or dead, $living; drawn through a turn: a house's builder ${house:-?}, at the stable ${stable:-?} (with the rule off ${ohouse:-?} and ${ostable:-?}); in a wall as drawn: the stable's while built ${swall:-?}, the storehouse's ${wall:-?} and ${bwall:-0} while its walls went up"
  FAIL=1
fi
# A route can reverse a team back and forth between the stockyard
# and one bend without crossing a wall. Check both arrival and motion.
tow=$(grep '^carts in tow:' "$L" | tail -1)
angle=$(num "$tow" 'turned at most *')
if grep -Eq '^the stable: .*2 horses in it, 2 carts;' "$L" &&
   grep -Eq 'in a stable.s pen or building for 0 s, its bed or its horse over one for 0 s;.*turned about where they stood 0 times;' <<<"$tow" &&
   [ "${angle:-360}" -le 12 ]; then
  echo "Both teams parked. No reversal into the storehouse. Largest step $angle degrees."
else
  echo "FAIL: expected two parked teams with no reversals at the bend. $tow"
  FAIL=1
fi
if ! grep -Eq "^food: day 31 0[.]0 h: .*storehouse: on the stockyard, (its roof's trimming|its yard|standing)" "$L"; then
  echo "FAIL: the storehouse has not reached roof trimming by the eleventh midnight"
  FAIL=1
fi
for at in "${stops[@]}"; do
  case "$at" in
    1.2083333) phase="the stable: being built" ;;
    5.2083333) phase="storehouse: on the stockyard, its frame " ;;
    10.1041667) phase="storehouse: on the stockyard, its roof " ;;
  esac
  was=$(grep '^storehouse: \|^the stable: ' "$TMP/save_$at.log" | tail -n 2 | sed 's/;.*//;s/, wood .*//' | tr '\n' ';' | cut -c1-110)
  if ! grep -q "^$phase" "$TMP/save_$at.log"; then
    echo "FAIL: expected $phase at $at days, saw $was"
    FAIL=1
  fi
  if [ -n "$(grep '^state: ' "$L")" ] && [ "$(grep '^state: ' "$TMP/on_$at.log")" = "$(grep '^state: ' "$L")" ]; then
    echo "saved at $at days ($was) and run on to day $days: the straight run's state"
  else
    echo "FAIL: saved at $at days ($was), it does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/on_$at.log" | head -n 1 | cut -c1-100)"
    FAIL=1
  fi
done
was=$(grep '^  house ' "$TMP/street_save.log" | sed 's/^  house [0-9]* (\([A-Z]*\).*/\1/' | tr '\n' ' ' | tr 'A-Z' 'a-z')
if [ -n "$(grep '^state: ' "$TMP/street.log")" ] && [ "$(grep '^state: ' "$TMP/street_on.log")" = "$(grep '^state: ' "$TMP/street.log")" ]; then
  echo "a street of hovels at 45 degrees on rising ground saved at 2.3125 days (${was}) and run on to the sixth day: the straight run's state"
else
  echo "FAIL: a street of hovels at 45 degrees saved at 2.3125 days (${was}) does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/street_on.log" | head -n 1 | cut -c1-100)"
  FAIL=1
fi
rm -rf "$TMP"
exit $FAIL
