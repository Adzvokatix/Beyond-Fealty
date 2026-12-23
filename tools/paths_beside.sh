#!/bin/bash
# Paths lie side by side (John, 2026-12-09: "Paths no longer overlap, so when you're building hovels and
# connecting them to the square, whatever, the paths connect together along their length.  They don't
# overlap.  Same with the stable, same with the stockyard"; his page of that day: "HOVEL PATHWAY + SQUARE
# PATHWAY = 2m"; Castle.Colony.Set_Paths_Beside, on by default; --no-paths-beside: a zone takes the path
# it is put down along, whosever it is, as before).
# The tests' colony on a square squarely (1238 1058) and on one at 45 degrees (840 840), each with a
# stockpile, the stockyard and a stable put down along the square's own path and housing pulled along it
# (at 45 degrees on the third morning: pulled at the founding the carts come to stand where that stable
# is to be, and it is refused for them; pulled on the second, the lord's cart still stands in its path;
# with the rule and without), fourteen days.  Each fails unless
#   the stockpile's and the stockyard's own paths are laid new for the whole of their fronts (the runner's
#     lines as each is put down), and the housing's path is new for all its length (nine metres more
#     of it than with the rule off, when what lies along the square's side is the square's own path);
#   two paths lie side by side along thirty metres or more of the paths there are (colony_run
#     --width-stats: every stretch looked at each half metre, the path across it from 1.5 to 2.5 m);
#   no block column between two paths, or between a path and a zone beside it, is earth still to lay at
#     the end (--verge-stats: aslant a row of blocks lies between two strips, and is the path's to lay);
#   the storehouse and the stable stand, a hovel stands, thirteen live and nobody is said to be starving;
# and unless the same layout with --no-paths-beside has no two paths side by side and the stockpile's path
# all of it lying there already (the count must go on seeing what the rule is for).  Then the squarely layout saved on its third day, loaded and run on: the straight
# run's state.
# And, since 2026-12-13, how the two paths lie across their join (the rule set's rule 6; Castle.Colony.
# Set_Join_Level, --no-join-level: of two paths side by side one leads, the square's own path or the one
# ordered first, and the other is laid at its row where that is a block off its own line; colony_run
# --join-stats, the pairs of block columns straight across a join): each layout fails unless fewer of those
# pairs lie a block or more apart with the rule than with --no-join-level, squarely no more than half as
# many (41 for 101 of 196; at 45 degrees, where the square's own path lies at its floor's level two blocks
# under the path beside it for much of a side, 183 for 219 of 407: a bank between two paths is left), and
# unless with --no-join-level fifty or more do.
# (Both layouts are on the square of eleven metres, --square-11, which they were laid out round; the
# square of fifteen is in tools/today_check.sh and tools/corner_store.sh.  And with their stockpiles
# stepped, --no-pile-flat: the squarely one is laid out round his hillside stockpile, cut sixteen blocks
# when made one level; the one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/paths_beside.sh         (about half a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
# (--no-pile-ring: these layouts and their counts are of stockpiles with the path along their front alone.
# With a stockpile's pathway round it, 2026-12-10, the housing pulled later at 45 degrees is read along
# the stockpile's own side stretch, the nearer path that runs its way, and is refused for the camp in
# its way: tools/pile_ring.sh has housing pulled along such a stretch where it is meant to be.)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square-11 --no-pile-ring --no-pile-flat"
SQUARELY="--square 1238 1058 0 --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 --housing-pull 1246 1053 1246 1076 0 --later 24 stable-box 1224.5 1058 2"
ASLANT="--square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --later 24 stable-box 849.55 830.45 5 --later 54 housing-pull 821.5 835.5 837.5 851.5 0"
DAYS=14
site() {  # NAME LAYOUT...
  local name=$1; shift
  for arm in on off own; do
    $BIN/colony_run $BAND "$@" $([ $arm = off ] && echo --no-paths-beside) $([ $arm = own ] && echo --no-join-level) $EXTRA \
      --days $DAYS --log-hours 24 --who --width-stats --verge-stats --box-stats --join-stats > "$TMP/$name.$arm.log" 2>&1
  done
  local L="$TMP/$name.on.log" O="$TMP/$name.off.log" W="$TMP/$name.own.log"
  # (the pairs of block columns straight across a join of two paths side by side, the square's own path's
  # with them: how many, and how many a block or more apart)
  joins() { grep '^  joins: two ' "$1" | sed -E 's/.*: ([0-9]+) pairs; ([0-9]+) at one row, ([0-9]+) a block apart, ([0-9]+) two blocks.*/\1 \3 \4/' | awk -v want="$2" '{ p += $1; a += $2 + $3 } END { print (want == "pairs" ? p + 0 : a + 0) }'; }
  local jp ja ja0
  jp=$(joins "$L" pairs); ja=$(joins "$L" apart); ja0=$(joins "$W" apart)
  local pile yard pull two two0 left stands stable homes living starving pile0 pull0
  pile=$(grep '^stockpile put down:' "$L" | head -n 1 | sed -E 's/.*, ([0-9.]+) m of it new.*/\1/')
  yard=$(grep '^stockyard put down:' "$L" | head -n 1 | sed -E 's/.*, ([0-9.]+) m of it new.*/\1/')
  pull=$(grep 'housing pulled' "$L" | head -n 1 | sed -E 's/.*: ([0-9.]+) m of path new.*/\1/')
  two=$(grep '^path widths:' "$L" | tail -n 1 | sed -E 's/.* ([0-9.]+) m two side by side.*/\1/')
  left=$(grep '^between the paths and the zones' "$L" | tail -n 1 | sed -E 's/.* ([0-9]+) earth still to lay.*/\1/')
  stands=$(grep '^storehouse:' "$L" | tail -n 1 | grep -c 'on the stockyard, standing')
  stable=$(grep '^the stable:' "$L" | tail -n 1 | grep -c 'its building and its pen stand')
  homes=$(grep '^housing:' "$L" | tail -n 1 | sed -E 's/^housing: ([0-9]+) standing.*/\1/')
  living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
  starving=$(grep -c 'starving\|has died' "$L")
  pile0=$(grep '^stockpile put down:' "$O" | head -n 1 | sed -E 's/.*, ([0-9.]+) m of it new.*/\1/')
  pull0=$(grep 'housing pulled' "$O" | head -n 1 | sed -E 's/.*: ([0-9.]+) m of path new.*/\1/')
  two0=$(grep '^path widths:' "$O" | tail -n 1 | sed -E 's/.* ([0-9.]+) m two side by side.*/\1/')
  local said="$name, $DAYS days: the stockpile's own path ${pile:-?} m new, the stockyard's ${yard:-?} m, the housing's ${pull:-?} m; two paths side by side along ${two:-?} m; ${left:-?} block columns between them or beside a zone still to lay; the storehouse stands ($stands), the stable ($stable), ${homes:-?} hovels; ${living:-?}; with --no-paths-beside ${two0:-?} m side by side, the stockpile's path ${pile0:-?} m new, the housing's ${pull0:-?} m (the rest of it the square's own); of ${jp:-?} pairs of block columns straight across a join ${ja:-?} lie a block or more apart, ${ja0:-?} with --no-join-level"
  if awk -v p="${pile:-0}" -v y="${yard:-0}" -v t="${two:-0}" -v t0="${two0:-9}" -v p0="${pile0:-9}" -v h="${pull:-0}" -v h0="${pull0:-99}" \
       'BEGIN { exit !(p >= 10.0 && y >= 20.0 && t >= 30.0 && t0 == 0.0 && p0 == 0.0 && h >= h0 + 9.0) }' \
     && [ "$left" = 0 ] && [ "$stands" = 1 ] && [ "$stable" = 1 ] \
     && [ "${jp:-0}" -ge 100 ] && [ "${ja:-999}" -lt "${ja0:-0}" ] && [ "${ja0:-0}" -ge 50 ] \
     && { [ "$name" != squarely ] || [ $((2 * ${ja:-999})) -le "${ja0:-0}" ]; } \
     && [ "${homes:-0}" -ge 1 ] && [ "$living" = "13 living" ] && [ "$starving" = 0 ]; then
    echo "$said"
  else
    echo "FAIL: $said (lines of starving or dying: $starving)"
    touch "$TMP/failed"
  fi
}
site "squarely" $SQUARELY &
site "at 45 degrees" $ASLANT &
( $BIN/colony_run $BAND $SQUARELY $EXTRA --days 6 --log-hours 24 > "$TMP/straight.log" 2>&1 ) &
( $BIN/colony_run $BAND $SQUARELY $EXTRA --days 3 --log-hours 24 --save "$TMP/half.castle" > "$TMP/save.log" 2>&1
  $BIN/colony_run --seed 1 --load "$TMP/half.castle" $EXTRA --days 3 --log-hours 24 > "$TMP/on.log" 2>&1 ) &
wait
if [ -n "$(grep '^state: ' "$TMP/straight.log")" ] && [ "$(grep '^state: ' "$TMP/on.log")" = "$(grep '^state: ' "$TMP/straight.log")" ]; then
  echo "the squarely layout saved on its third day and run on to the sixth: the straight run's state"
else
  echo "FAIL: the squarely layout saved on its third day does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/on.log" | head -n 1 | cut -c1-100)"
  touch "$TMP/failed"
fi
[ -e "$TMP/failed" ] && { [ -n "$KEEP" ] && cp "$TMP"/*.log "$KEEP"/ 2>/dev/null; rm -rf "$TMP"; exit 1; }
[ -n "$KEEP" ] && cp "$TMP"/*.log "$KEEP"/ 2>/dev/null
rm -rf "$TMP"
exit 0
