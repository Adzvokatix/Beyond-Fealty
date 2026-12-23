#!/bin/bash
# A stockpile's pathway goes round its perimeter (the overhaul's second step, 2026-12-10: his "The only
# zones right now that get paths around their perimeter are the stockpiles and the square"; his pages:
# "PATHWAY PEREMETER", "PATH +1m", "HOVEL + STOCKPILE PATH +2m", "ROAD 2m" from the stockpile's corner;
# Castle.Colony.Set_Pile_Ring, on by default; --no-pile-ring: the path along its front alone, as before).
#
# The tests' colony on a square of fifteen metres:
# 1. squarely, a stockpile held free east of the square (1250 1050, its front to the west; until the
#    evening of 2026-12-11 north of it, where the land rises three and a half metres across it and a
#    stockpile to be made one level is refused since: Set_Pile_Fall), and housing pulled on the second day
#    along its north side's stretch: fourteen days.  It fails unless the stockpile is put down with three stretches of
#    pathway beyond its front's (34.5 m, nothing left out: since 2026-12-12 it keeps a strip a block column
#    wide round it for its walls, Set_Pile_Rim, and its pathway lies beyond that), every block column
#    within a path's width of its box and that strip is laid as path at the end or is a wall's top of stone
#    (colony_run --ring-stats: 880, of which the walls' tops are said apart), none of them still to lay,
#    four at the most nobody's (a corner of the strip where no wall stands and no path treads) and none
#    of the strip a footpath over stone, the housing is pulled as a line of its own beside that stretch (12 m of path new) with two paths
#    side by side along ten metres or more, thirteen live and nobody is said to be starving; and unless
#    with --no-pile-ring (the stockpile alone) three sides of four are nobody's ground (400 block columns
#    or more) and nothing is said of a pathway.
# 2. the same stockpile with a road ordered from the end of its front on the second day, six days: the road
#    is planned as two paths and nothing of any path is left to lay.
# 3. at 45 degrees, a stockpile along the square's own path: fourteen days, the same of its pathway (927
#    block columns; at most sixteen of them nobody's: beyond its corners).
# 4. the game as it is played (tools/today_run.sh: its stockpile is put down on the third morning at the far
#    end of a road), 41 days: the same of that stockpile's pathway.
# 5. that stockpile alone, saved with its pathway part laid, and run on to the third day: the straight run's
#    state.  The moment is the first of a few, from half a day to a day, at which the save's own count says
#    some of its pathway is laid and some still to lay (until 2026-12-11 half a day was such a moment: 84 of
#    692; with the stockpile made one level by default its walls come first, and at half a day none of its
#    pathway is laid: 0 of 692, then 429 at thirteen and a half hours).
# Nothing here measures what the longer path costs the band: only that it is ordered, laid, and what lies
# beside it.
#   tools/pile_ring.sh         (about a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
FAIL=0
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
SQUARELY="--square 1222 1050 0 --stockpile-box 1250 1050 6"
PULL="--later 30 housing-pull 1244 1056.5 1256 1056.5 0"
ROAD="--later 30 road 1244 1044.5 1244 1012"
ASLANT="--square 840 840 1 --stockpile-box 831.4 831.4 3"
STATS="--log-hours 1 --who --ring-stats --width-stats --box-stats"

( $BIN/colony_run $BAND $SQUARELY $PULL --days 14 $STATS > "$TMP/sq.log" 2>&1 || echo "exit $?" >> "$TMP/sq.log" ) &
( $BIN/colony_run $BAND $SQUARELY --no-pile-ring --days 14 $STATS > "$TMP/sq_off.log" 2>&1 || echo "exit $?" >> "$TMP/sq_off.log" ) &
( $BIN/colony_run $BAND $SQUARELY $ROAD --days 6 $STATS > "$TMP/road.log" 2>&1 || echo "exit $?" >> "$TMP/road.log" ) &
( $BIN/colony_run $BAND $ASLANT --days 14 $STATS > "$TMP/as.log" 2>&1 || echo "exit $?" >> "$TMP/as.log" ) &
( BIN=$BIN tools/today_run.sh 41 --ring-stats > "$TMP/today.log" 2>&1 || echo "exit $?" >> "$TMP/today.log" ) &
( $BIN/colony_run $BAND $SQUARELY --days 3 $STATS > "$TMP/straight.log" 2>&1 || echo "exit $?" >> "$TMP/straight.log" ) &
MOMENTS="0.5 0.5625 0.625 0.75 1"       # (days, each on a rebuild: a sixteenth of a day is thirty colony seconds times three)
for at in $MOMENTS; do
  ( $BIN/colony_run $BAND $SQUARELY --days $at --save "$TMP/half_$at.castle" $STATS > "$TMP/half_$at.log" 2>&1 || echo "exit $?" >> "$TMP/half_$at.log" ) &
done
wait
# (the first moment at which its pathway is part laid, by the save's own count)
AT=""
for at in $MOMENTS; do
  read -r a l t z b <<< "$(grep '^ring at the end: zone' "$TMP/half_$at.log" | tail -n 1 \
    | sed -E 's/.*: *([0-9]+) block columns within a path.s width of its box: *([0-9]+) laid as path, *([0-9]+) a path.s still to lay, *([0-9]+) another zone.s, *([0-9]+) nobody.s.*/\1 \2 \3 \4 \5/')"
  if [ "${l:-0}" -ge 1 ] 2>/dev/null && [ "${t:-0}" -ge 1 ] 2>/dev/null; then AT=$at; break; fi
done
if [ -n "$AT" ]; then
  cp "$TMP/half_$AT.log" "$TMP/half.log"
  $BIN/colony_run --seed 1 --load "$TMP/half_$AT.castle" --days "$(echo "3 - $AT" | bc)" $STATS > "$TMP/on.log" 2>&1 || echo "exit $?" >> "$TMP/on.log"
fi

ring() {  # LOG: "ALL LAID TOLAY ZONED BARE" of the last stockpile's line at the end
  grep '^ring at the end: zone' "$1" | tail -n 1 \
    | sed -E 's/.*: *([0-9]+) block columns within a path.s width of its box: *([0-9]+) laid as path, *([0-9]+) a path.s still to lay, *([0-9]+) another zone.s, *([0-9]+) nobody.s.*/\1 \2 \3 \4 \5/'
}
walled() {  # LOG: of those, the tops of stone of its walls in the strip it keeps for them (Set_Pile_Rim; 0: none, or no strip)
  local w; w=$(grep '^ring at the end: zone' "$1" | tail -n 1 | sed -n -E "s/.*; and *([0-9]+) a wall.s top of stone in the strip.*/\1/p"); echo "${w:-0}"
}
rim_over() {  # LOG: block columns of its strip that are a path's footpath over stone (the pathway run over the stone)
  grep '^rim at the end: zone' "$1" | tail -n 1 | sed -n -E "s/.*stone to the top, *([0-9]+) a path.s footpath over the stone.*/\1/p"
}
said() {  # LOG: "STRETCHES METRES LEFT" of the stockpile's pathway as it was put down
  grep 'stockpile put down:' "$1" | tail -n 1 | sed -n -E 's/.*its pathway round it: *([0-9]+) stretches, ([0-9.]+) m, *([0-9]+) parts left out.*/\1 \2 \3/p'
}
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
starving() { grep -c 'starving\|has died of hunger' "$1"; }
broken() { grep -c '^exit \|raised ' "$1"; }

# ---- 1. squarely, with housing pulled along its north side's stretch
read -r all laid tolay zoned bare <<< "$(ring "$TMP/sq.log")"
read -r n_str metres left <<< "$(said "$TMP/sq.log")"
read -r all0 laid0 tolay0 zoned0 bare0 <<< "$(ring "$TMP/sq_off.log")"
pull=$(grep 'housing pulled' "$TMP/sq.log" | head -n 1 | sed -E 's/.*: ([0-9.]+) m of path new.*/\1/')
two=$(grep '^path widths:' "$TMP/sq.log" | tail -n 1 | sed -E 's/.* ([0-9.]+) m two side by side.*/\1/')
said0=$(said "$TMP/sq_off.log")
if [ "$(broken "$TMP/sq.log")" = 0 ] && [ "$(broken "$TMP/sq_off.log")" = 0 ] \
   && [ "$n_str" = 3 ] && [ "$left" = 0 ] && [ "${all:-0}" -ge 800 ] && [ $((laid + $(walled "$TMP/sq.log") + bare)) = "$all" ] \
   && [ "$tolay" = 0 ] && [ "$bare" -le 4 ] && [ "$(walled "$TMP/sq.log")" -ge 1 ] && [ "$(rim_over "$TMP/sq.log")" = 0 ] \
   && [ -n "$pull" ] && [ "$(echo "${two:-0} >= 10" | bc)" = 1 ] \
   && [ "$(living "$TMP/sq.log")" = "13 living" ] && [ "$(starving "$TMP/sq.log")" = 0 ] \
   && [ -z "$said0" ] && [ "${bare0:-0}" -ge 400 ]; then
  echo "squarely, 14 days: a stockpile put down with $n_str stretches of pathway beyond its front's ($metres m, none left out): of $all block columns within a path's width of its box and the strip it keeps for its walls $laid laid as path, $(walled "$TMP/sq.log") a wall's top of stone, $bare nobody's (a corner's), none a footpath over stone; housing pulled along its north side's stretch as a line of its own ($pull m of path new), two paths side by side along $two m; 13 living; with --no-pile-ring, the stockpile alone, $bare0 of the $all0 are nobody's ground"
else
  echo "FAIL: squarely, 14 days: the stockpile's pathway said as ${n_str:-?} stretches (3), ${metres:-?} m, ${left:-?} parts left out (0); of ${all:-?} block columns within a path's width of its box ${laid:-?} are laid as path and $(walled "$TMP/sq.log") a wall's top of stone (all but the nobody's), ${tolay:-?} still to lay (0), ${bare:-?} nobody's (4 at the most), $(rim_over "$TMP/sq.log") of its strip a footpath over stone (0); the housing pulled along its east side: ${pull:-not pulled} m of path new, ${two:-?} m of two paths side by side (10 at the least); $(living "$TMP/sq.log"), $(starving "$TMP/sq.log") lines of someone starving; with --no-pile-ring '${said0}' said of a pathway (nothing) and ${bare0:-?} block columns nobody's (400 at the least); $(broken "$TMP/sq.log") and $(broken "$TMP/sq_off.log") runs broken"
  FAIL=1
fi

# ---- 2. a road from the end of its front
read -r all laid tolay zoned bare <<< "$(ring "$TMP/road.log")"
road=$(grep 'road planned:' "$TMP/road.log" | head -n 1 | sed -E 's/.*road planned: ([0-9]+) blocks of footpath to lay, two paths side by side.*/\1/')
left_m=$(grep '^path widths:' "$TMP/road.log" | tail -n 1 | grep -c 'stretches')
two=$(grep '^path widths:' "$TMP/road.log" | tail -n 1 | sed -E 's/.* ([0-9.]+) m two side by side.*/\1/')
if [ "$(broken "$TMP/road.log")" = 0 ] && [ -n "$road" ] && [ "$road" -ge 500 ] 2>/dev/null && [ $((laid + $(walled "$TMP/road.log") + bare)) = "$all" ] && [ "${all:-0}" -ge 800 ] \
   && [ "$tolay" = 0 ] && [ "$bare" -le 4 ] && [ "$(echo "${two:-0} >= 30" | bc)" = 1 ] && [ "$(living "$TMP/road.log")" = "13 living" ]; then
  echo "a road ordered from the end of its front on the second day, 6 days: planned as two paths ($road blocks), two paths side by side along $two m; of $all block columns round the stockpile $laid laid as path, $(walled "$TMP/road.log") a wall's top of stone, $bare nobody's; 13 living"
else
  echo "FAIL: a road ordered from the end of its front: planned as two paths of ${road:-none} blocks (500 at the least), ${two:-?} m of two paths side by side (30 at the least); of ${all:-?} block columns round the stockpile ${laid:-?} laid as path and $(walled "$TMP/road.log") a wall's top of stone (all but the nobody's), ${tolay:-?} still to lay (0), ${bare:-?} nobody's (4 at the most); $(living "$TMP/road.log"); $(broken "$TMP/road.log") runs broken"
  FAIL=1
fi

# ---- 3. at 45 degrees, along the square's own path
read -r all laid tolay zoned bare <<< "$(ring "$TMP/as.log")"
read -r n_str metres left <<< "$(said "$TMP/as.log")"
if [ "$(broken "$TMP/as.log")" = 0 ] && [ "$n_str" = 3 ] && [ "$left" = 0 ] && [ "${all:-0}" -ge 800 ] \
   && [ $((laid + $(walled "$TMP/as.log") + bare)) = "$all" ] && [ "$tolay" = 0 ] && [ "$bare" -le 16 ] && [ "$(rim_over "$TMP/as.log")" = 0 ] \
   && [ "$(living "$TMP/as.log")" = "13 living" ] && [ "$(starving "$TMP/as.log")" = 0 ]; then
  echo "at 45 degrees, 14 days: a stockpile along the square's own path put down with $n_str stretches of pathway beyond its front's ($metres m, none left out): of $all block columns within a path's width of its box and its strip $laid laid as path, $(walled "$TMP/as.log") a wall's top of stone, $bare nobody's (beyond its corners), none a footpath over stone; 13 living"
else
  echo "FAIL: at 45 degrees, 14 days: the stockpile's pathway said as ${n_str:-?} stretches (3), ${metres:-?} m, ${left:-?} parts left out (0); of ${all:-?} block columns within a path's width of its box ${laid:-?} are laid as path, $(walled "$TMP/as.log") a wall's top of stone, ${tolay:-?} still to lay (0), ${zoned:-?} another zone's, ${bare:-?} nobody's (16 at the most), $(rim_over "$TMP/as.log") of its strip a footpath over stone (0); $(living "$TMP/as.log"), $(starving "$TMP/as.log") lines of someone starving; $(broken "$TMP/as.log") runs broken"
  FAIL=1
fi

# ---- 4. the game as it is played
read -r all laid tolay zoned bare <<< "$(ring "$TMP/today.log")"
read -r n_str metres left <<< "$(grep 'stockpile put down' "$TMP/today.log" | tail -n 1 | sed -n -E 's/.*its pathway round it: *([0-9]+) stretches, ([0-9.]+) m, *([0-9]+) parts left out.*/\1 \2 \3/p')"
if [ "$(broken "$TMP/today.log")" = 0 ] && [ "${all:-0}" -ge 800 ] && [ $((laid + zoned + $(walled "$TMP/today.log") + bare)) = "$all" ] && [ "$tolay" = 0 ] && [ "$bare" -le 4 ] \
   && [ "$(living "$TMP/today.log")" = "13 living" ]; then
  echo "the game as it is played, 41 days: its stockpile at the far end of the road: of $all block columns within a path's width of its box and its strip $laid laid as path, $zoned another zone's, $bare nobody's, none still to lay; 13 living"
else
  echo "FAIL: the game as it is played, 41 days: its stockpile's pathway: of ${all:-?} block columns within a path's width of its box ${laid:-?} laid as path, ${tolay:-?} still to lay (0), ${zoned:-?} another zone's, ${bare:-?} nobody's (4 at the most); $(living "$TMP/today.log"); $(broken "$TMP/today.log") runs broken"
  FAIL=1
fi

# ---- 5. saved with the pathway half laid, run on
want=$(grep '^state:' "$TMP/straight.log" | awk '{print $2}')
got=$(grep '^state:' "$TMP/on.log" | awk '{print $2}')
read -r all laid tolay zoned bare <<< "$(grep '^ring at the end: zone' "$TMP/half.log" | tail -n 1 | sed -E 's/.*: *([0-9]+) block columns within a path.s width of its box: *([0-9]+) laid as path, *([0-9]+) a path.s still to lay, *([0-9]+) another zone.s, *([0-9]+) nobody.s.*/\1 \2 \3 \4 \5/')"
if [ -n "$want" ] && [ "$got" = "$want" ] && [ "${tolay:-0}" -ge 1 ] && [ "${laid:-0}" -ge 1 ]; then
  echo "that stockpile alone, saved after $AT days with its pathway part laid ($laid of $all block columns) and run on to the third day: the straight run's state ($want)"
else
  echo "FAIL: that stockpile alone, saved with its pathway part laid at the first of $MOMENTS days at which it is (${AT:-none}: ${laid:-?} of ${all:-?} block columns of its pathway laid, ${tolay:-?} still to lay: some of each) and run on to the third day: state ${got:-none}, the straight run's ${want:-none}"
  FAIL=1
fi
exit $FAIL
