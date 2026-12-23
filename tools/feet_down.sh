#!/bin/bash
# Nobody stands in the air (2026-12-12; Castle.Colony.Set_Feet_Down, --no-feet-down; John, of the count of those
# standing at a stockpile's cut with nothing under them: "Serfs in the air is a fault").  A cell of the walking
# map is four block columns and has a floor where two of them stand on ground; one who stopped in such a cell
# over a column that is the hole stood with nothing under its feet (the drawn figure at the foot of the bank it
# was on, or in the air over a deeper one).  Now one who has stopped so is stood on the block column beside it
# that bears it.  (tools/colony_check holds the case alone: one stopped at a walled stockpile's back edge.)
#
# Three of the awkward squares of tools/square_sites.sh's part 2, each with a stockpile on every side (its
# site(), copied: the square of eleven and the overhaul's path rules held off, as those places were written;
# the stockpiles made one level by the band, walled, with their strips and pathways, as the game has them),
# twelve days each, with the rule and with --no-feet-down.  They are the three of the fourteen at which the
# count found the most standing so on 2026-12-12 (26, 8 and 13 serf-seconds of 224,640 each).
# 1. each fails unless with the rule nobody stands still for a second more than half a metre over the ground of
#    its own block column (colony_run --feet-stats: of each second's look at each of the thirteen), every
#    stockpile put down is made level by the band and thirteen live; and unless with --no-feet-down somebody
#    does stand so (the count must go on seeing what the rule is for).
# 2. each fails if one was stood down more often than STOOD_MOST times in its twelve days (a member sent back to
#    the same edge by its work and stood down again, bout after bout, would be thousands).
# 3. the first of them saved on its first afternoon, its stockpiles' ground part made, and run on to the
#    twelfth day: the straight run's state.
# Of those standing only.  One walking along a rim still passes over the corner of the hole: the count's
# "(moving or not) more than a metre over it" is said here, not held.
# **Its two halves are run on stockpiles walled sheer** (--no-wall-steps, since the evening of 2026-12-12): the
# hole one stopped over was the cut at the foot of a sheer wall, and with a stockpile's walls stepped
# (Set_Wall_Steps) one of the three squares has nobody standing so with the rule off, so the half that must
# go on finding the fault found nothing there.  And each square is run once more as the game has it, its
# stockpiles' walls stepped: it fails unless nobody stands in the air there either and thirteen live.
#   tools/feet_down.sh       (about a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
FAIL=0
STOOD_MOST=400
J13="--band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
COMMON="--day 20 --time 7 --log-hours 24 --winter-store 10 --reserve meat 60 --no-paths-beside --no-cart-roads --square-11"
STATS="--feet-stats --flat-scan --box-stats"

boxes() {  # X Y WAY: a stockpile held against each side of the square, as square_sites.sh's site() has them
  local X=$1 Y=$2
  if [ "$3" = 0 ]; then
    echo "--stockpile-box $(echo "$X + 11.7" | bc) $(echo "$Y + 0.4" | bc) 6 --stockpile-box $(echo "$X - 11.7" | bc) $(echo "$Y + 0.4" | bc) 2 --stockpile-box $(echo "$X + 0.4" | bc) $(echo "$Y + 11.7" | bc) 0 --stockpile-box $(echo "$X + 0.4" | bc) $(echo "$Y - 11.7" | bc) 4"
  else
    echo "--stockpile-box $(echo "$X - 7.76" | bc) $(echo "$Y + 7.76" | bc) 1 --stockpile-box $(echo "$X + 7.76" | bc) $(echo "$Y - 7.76" | bc) 5 --stockpile-box $(echo "$X + 7.76" | bc) $(echo "$Y + 7.76" | bc) 7 --stockpile-box $(echo "$X - 7.76" | bc) $(echo "$Y - 7.76" | bc) 3"
  fi
}
run() {  # NAME X Y WAY DAYS [options]
  local name=$1 X=$2 Y=$3 W=$4 D=$5; shift 5
  ( $BIN/colony_run --seed 1 --square $X $Y $W $COMMON $J13 $(boxes $X $Y $W) --days $D $STATS "$@" > "$TMP/$name.log" 2>&1 \
      || echo "exit $?" >> "$TMP/$name.log" ) &
}
SITES="1172_1092_1 1160_1090_0 816_964_1"
for s in $SITES; do
  set -- $(echo $s | tr '_' ' ')
  run on_$s $1 $2 $3 12 --no-wall-steps
  run off_$s $1 $2 $3 12 --no-wall-steps --no-feet-down
  run step_$s $1 $2 $3 12
done
set -- $(echo ${SITES%% *} | tr '_' ' ')
run saved $1 $2 $3 0.5 --no-wall-steps --save "$TMP/half.castle"
wait
( $BIN/colony_run --seed 1 --load "$TMP/half.castle" --days 11.5 $STATS > "$TMP/loaded.log" 2>&1 || echo "exit $?" >> "$TMP/loaded.log" )

broken() { grep -c '^exit \|raised \|load failed' "$1"; }
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
seen() { grep '^feet: of' "$1" | tail -n 1 | sed -n -E 's/^feet: of *([0-9]+) serf-seconds.*/\1/p'; }
air() { grep '^feet: of' "$1" | tail -n 1 | sed -n -E 's/.*; *([0-9]+) standing still more than half a metre over the ground of their own block column.*/\1/p'; }
deep() { grep '^feet: of' "$1" | tail -n 1 | sed -n -E 's/.*column, *([0-9]+) \(moving or not\) more than a metre over it.*/\1/p'; }
stood() { grep '^stood down:' "$1" | tail -n 1 | sed -n -E 's/^stood down: *([0-9]+) times.*/\1/p'; }
put() { grep -c 'stockpile put down' "$1"; }
made() { grep -c "the band's: *0 block columns of its ground still to make level; made" "$1"; }

# ---- 1 and 2. three awkward squares, with the rule and without
for s in $SITES; do
  on="$TMP/on_$s.log"; off="$TMP/off_$s.log"; at=$(echo $s | sed -E 's/^([0-9]+)_([0-9]+)_([01])$/\1 \2, turned \3/')
  a_on=$(air "$on"); a_off=$(air "$off"); n=$(stood "$on"); p=$(put "$on"); m=$(made "$on")
  if [ "$(broken "$on")" = 0 ] && [ "$(broken "$off")" = 0 ] && [ "$a_on" = 0 ] && [ "${a_off:-0}" -ge 1 ] \
     && [ "${n:-0}" -ge 1 ] && [ "${n:-0}" -le $STOOD_MOST ] && [ "${p:-0}" -ge 1 ] && [ "$m" = "$p" ] \
     && [ "$(living "$on")" = "13 living" ] && [ "$(stood "$off")" = 0 ]; then
    echo "the square at $at, a stockpile on each side, 12 days: nobody stands still in the air (of $(seen "$on") serf-seconds none more than half a metre over the ground of its own block column; $n times one who had stopped over a hole was stood on the column beside it), its $p stockpiles made level by the band, 13 living; with --no-feet-down $a_off serf-seconds stand so (moving or not, more than a metre over it: $(deep "$on") and $(deep "$off"))"
  else
    echo "FAIL: the square at $at (its stockpiles walled sheer), 12 days: standing still more than half a metre over their own column ${a_on:-?} serf-seconds (0) of $(seen "$on"), one stood down ${n:-?} times (1 to $STOOD_MOST), ${m:-?} of ${p:-?} stockpiles made level, $(living "$on"); with --no-feet-down ${a_off:-?} serf-seconds (1 at the least), stood down $(stood "$off") times (0); $(broken "$on") and $(broken "$off") runs broken"
    FAIL=1
  fi
  # (and as the game has it, its stockpiles' walls stepped)
  st="$TMP/step_$s.log"; a_st=$(air "$st"); p=$(put "$st"); m=$(made "$st")
  if [ "$(broken "$st")" = 0 ] && [ "$a_st" = 0 ] && [ "${p:-0}" -ge 1 ] && [ "$m" = "$p" ] && [ "$(living "$st")" = "13 living" ]; then
    echo "  and with its stockpiles' walls stepped: nobody stands still in the air (of $(seen "$st") serf-seconds none; one stood down $(stood "$st") times; $(deep "$st") serf-seconds, moving or not, more than a metre over their own column, said and not held); $m of $p stockpiles made level, 13 living"
  else
    echo "FAIL: the square at $at, its stockpiles' walls stepped, 12 days: standing still more than half a metre over their own column ${a_st:-?} serf-seconds (0) of $(seen "$st"); ${m:-?} of ${p:-?} stockpiles made level; $(living "$st"); $(broken "$st") runs broken"
    FAIL=1
  fi
done

# ---- 3. saved on its first afternoon and run on
s=${SITES%% *}
want=$(grep '^state:' "$TMP/on_$s.log" | awk '{print $2}')
got=$(grep '^state:' "$TMP/loaded.log" | awk '{print $2}')
left=$(grep "the band's:" "$TMP/saved.log" | grep -c 'not yet made')
if [ "$(broken "$TMP/saved.log")" = 0 ] && [ "$(broken "$TMP/loaded.log")" = 0 ] && [ -n "$want" ] && [ "$want" = "$got" ] \
   && [ "$(air "$TMP/loaded.log")" = 0 ]; then
  echo "the first of them saved after half a day ($left of its stockpiles' ground still being made) and run on to the twelfth: the straight run's state ($want), nobody standing in the air"
else
  echo "FAIL: the first of them saved after half a day and run on to the twelfth: state ${got:-none} for the straight run's ${want:-none}; standing still in the air after the load $(air "$TMP/loaded.log") serf-seconds (0); $(broken "$TMP/saved.log") and $(broken "$TMP/loaded.log") runs broken"
  FAIL=1
fi
exit $FAIL
