#!/bin/bash
# A stable's banks are walled in stone, as every other zone's made level are (John, 2026-12-06, the
# afternoon: "we already have the rules for how things are built on different level terrain";
# Castle.Colony.Set_Stable_Walls, on by default; --no-stable-walls leaves them bare earth;
# docs/conventions/zones_meeting.md).  The tests' colony on a square at 45 degrees (840 840) with its
# stockpile and its stockyard, and, each for itself, a stable put down on the second morning:
#   east of the square on ground that falls away from it (the stable stands up to a metre and a half
#     over the land beside it, and is cut into it at its other end);
#   with its building's side to the square's own path, a block column from it.
# Each fails unless thirteen live, nobody is said to be starving, the stable stands, and (colony_run
# --edge-stats, read from the ground as it lies) there are sides of its ground with the land beside
# more than a block over or under, and on none of them earth shows (each is laid stone from its top
# down, or stone under a top that is a path's own, or rock); unless the
# square's own banks show none either (the rule's first holder: the count must go on seeing a wall);
# and unless, with the rule off, as many sides are counted or more and earth shows on most of them (the
# count must go on seeing what the rule is for).  **Since 2026-12-13 the stable's walls are stepped in a
# strip of their own** (Castle.Colony.Set_Stable_Rim; --no-stable-rim): the lift that holds its floor up
# stands in the strip beside it, flush with it, so fewer of its sides are off the land beside them with
# the walls than without (30 and 121 for 160 and 166).  Each fails too unless no block column beside it is a
# path's footpath over its stone (the line "beside the stable:"), every block column of its wall has nothing
# more to dig or lay and none waits (the strip's line "steps"), and both horses and both carts are in it; and
# unless with --no-stable-rim, the stable against its path and walled on its own edge, some footpath does
# lie over its stone (13 and 5 block columns: the count must go on seeing what the strip is for).
# Save at a rebuild when the first stable stands with some blocks of wall laid and some still to lay.
# Reload and compare with the uninterrupted run at the end of day three.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
# And a tree rooted beside a stable is read at its foot (2026-12-12; Castle.Colony.Set_Stable_Roots,
# --no-stable-roots; John: "why is gound considered lower around a tree? ... That makes no sense"): a
# trunk's two blocks in the ground are timber, and the walls' rule, looking down for the land's top, read
# past them, so the stable's level edge beside a tree was walled two rows deep.  A stable put down in the
# wood at 832 964 (tools/pile_flat.sh's square and its four stockpiles, the rules as they are), on level
# ground with trees rooted beside its edge: it fails unless no block of wall is wanted as it is put down,
# it stands within fourteen days with every block of its walls laid and thirteen live; and unless with
# --no-stable-roots stone is wanted as it is put down (6 blocks: three trees) and more of it is laid in the
# fourteen days than with the rule (183 blocks for 179: one of the three felled by then).
#   tools/zone_edges.sh           (about a minute, release; exits 1 on a failure)
#   tools/zone_edges.sh --wall-only  (save and reload the partly walled stable alone)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
num() { echo "$1" | sed -n "s/.*$2 *\([0-9][0-9]*\) $3.*/\1/p"; }
check_stable_wall() {
  local site="--later 24 stable-box 849.55 830.45 5"
  local straight saved part left expected resumed
  $BIN/colony_run $BAND $site --days 3 --log-hours 24 > "$TMP/straight.log" 2>&1 &
  straight=$!
  $BIN/colony_run $BAND $site --days 3 --log-hours 24 --until-stable-wall --save "$TMP/half.castle" > "$TMP/save.log" 2>&1 || touch "$TMP/failed"
  wait "$straight" || touch "$TMP/failed"
  saved=$(awk '/^stable checkpoint:/ {print $3; exit}' "$TMP/save.log")
  part=$(grep -o "its banks' walls [0-9]* of [0-9]* blocks laid" "$TMP/save.log" | tail -n 1)
  if [ -z "$saved" ] || ! echo "$part" | awk '{exit !($4 > 0 && $4 < $6)}'; then
    echo "FAIL: no standing stable with its walls partly laid by day three. Last count: $part"
    touch "$TMP/failed"
    return
  fi
  left=$(awk -v at="$saved" 'BEGIN {printf "%.12f", 3 - at / 1440}')
  $BIN/colony_run --seed 1 --load "$TMP/half.castle" --days "$left" --log-hours 24 > "$TMP/on.log" 2>&1 || touch "$TMP/failed"
  expected=$(grep '^state: ' "$TMP/straight.log" | tail -n 1)
  resumed=$(grep '^state: ' "$TMP/on.log" | tail -n 1)
  if [ -n "$expected" ] && [ "$expected" = "$resumed" ]; then
    echo "the first site saved at $saved s, the stable standing and $part, and run on to the third day: the straight run's state"
  else
    echo "FAIL: stable saved at $saved s with $part, resumed '$resumed', straight '$expected'"
    touch "$TMP/failed"
  fi
}
if [ "${1:-}" = --wall-only ]; then
  check_stable_wall
  status=0
  [ -e "$TMP/failed" ] && status=1
  rm -rf "$TMP"
  exit "$status"
fi

# Read the original hillside in the running site check. --joins-only
# is the short version for work on the square and the banks beside it.
slope=(--ground-map 819 839 845 859 --try-plan 841.375 853.625 17.5 838.375 852.375 19.5 2 --try-return --try-budget 25000 --try-cart 834.25 853.25 20 837.625 856.625 19.75)
if [ "${1:-}" = --joins-only ]; then
  status=0
  $BIN/colony_run $BAND --later 24 stable-box 831.5 848.7 3 --days 5 --log-hours 2 --edge-stats "${slope[@]}" \
    > "$TMP/joins.log" 2>&1 && python3 tools/zone_joins.py "$TMP/joins.log" || status=1
  if [ "$status" != 0 ]; then tail -6 "$TMP/joins.log"; fi
  rm -rf "$TMP"
  exit "$status"
fi

site() {  # NAME DAYS ORDER...
  local name=$1 days=$2 hours; shift 2
  local extra=()
  for arm in on off norim; do
    # The storehouse approach beside the path once stranded a builder
    # below the wall. Check meals between daily reports in the live arm.
    hours=24
    if [ "$arm" = on ]; then hours=1; fi
    extra=()
    if [ "$arm" = on ] && [ "$3" = 831.5 ]; then extra=("${slope[@]}"); fi
    $BIN/colony_run $BAND --later "$@" "${extra[@]}" $([ $arm = off ] && echo --no-stable-walls) $([ $arm = norim ] && echo --no-stable-rim) \
      --days $days --log-hours "$hours" --who --edge-stats > "$TMP/$name.$arm.log" 2>&1
  done
  local L="$TMP/$name.on.log" O="$TMP/$name.off.log" R="$TMP/$name.norim.log" v o c over under stone rock bare oover ounder obare cbare csteps starving living stands stones
  if [ "$3" = 831.5 ]; then python3 tools/zone_joins.py "$L" || touch "$TMP/failed"; fi
  local b bn st pover npover swalls sdone swaits in_it
  # (its walls stepped in a strip of their own, Set_Stable_Rim: the line "beside the stable:" and the strip's "steps")
  b=$(grep '^beside the stable:' "$L" | tail -n 1); bn=$(grep '^beside the stable:' "$R" | tail -n 1)
  st=$(grep '^steps at the end: zone' "$L" | tail -n 1)
  pover=$(num "$b" "stone to the top," "a path's footpath over the stone"); npover=$(num "$bn" "stone to the top," "a path's footpath over the stone")
  swalls=$(num "$st" "rings:" "block columns of wall"); sdone=$(num "$st" "lifts [0-9]*)," "of them with nothing more"); swaits=$(num "$st" "a ring a lift;" "waiting for their path")
  in_it=$(grep 'the stable: its building and its pen stand' "$L" | tail -n 1 | grep -c '2 horses in it.*, 2 carts')
  v=$(grep '^at the edge of the stable' "$L" | tail -n 1)
  o=$(grep '^at the edge of the stable' "$O" | tail -n 1)
  c=$(grep '^at the edge of the camp' "$L" | tail -n 1)
  over=$(num "$v" "its own;" "with the land"); under=$(num "$v" "block over," "more than a block under")
  stone=$(num "$v" "of those" "laid stone"); rock=$(num "$v" "laid stone," "rock or boards"); bare=$(num "$v" "boards," "bare earth")
  oover=$(num "$o" "its own;" "with the land"); ounder=$(num "$o" "block over," "more than a block under"); obare=$(num "$o" "boards," "bare earth")
  cbare=$(num "$c" "boards," "bare earth"); csteps=$(( $(num "$c" "its own;" "with the land") + $(num "$c" "block over," "more than a block under") ))
  starving=$(grep -c 'starving\|has died' "$L")
  living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
  stands=$(grep -c 'the stable: its building and its pen stand' "$L")
  stones=$(grep -o '[0-9]* of [0-9]* stones' "$L" | tail -n 1)
  if [ "$starving" = 0 ] && [ "$living" = "13 living" ] && [ "$stands" -gt 0 ] && [ $((over + under)) -gt 0 ] && [ "$bare" = 0 ] \
     && [ $((stone + rock)) = $((over + under)) ] && [ "$csteps" -gt 0 ] && [ "$cbare" = 0 ] \
     && [ $((oover + ounder)) -ge $((over + under)) ] && [ $((2 * obare)) -gt $((oover + ounder)) ] \
     && [ "$pover" = 0 ] && [ -n "$swalls" ] && [ "$swalls" -gt 0 ] && [ "$sdone" = "$swalls" ] && [ "$swaits" = 0 ] && [ "$in_it" = 1 ] \
     && [ "$(grep -c 'raised \|^exit ' "$R")" = 0 ] && [ -n "$npover" ] && [ "$npover" -gt 0 ]; then
    echo "$name, its walls stepped in a strip of their own: $swalls block columns of wall, each with nothing more to dig or lay, none waiting; no footpath over its stone ($npover block columns with --no-stable-rim); both horses and both carts in it"
    echo "$name: thirteen living, nobody said to be starving, the stable stands; $((over + under)) sides of its ground with the land beside more than a block over ($over) or under ($under): $stone of laid stone, $rock of rock, none of bare earth (the square's own $csteps: none bare); with the rule off $((oover + ounder)) sides and $obare of them bare earth"
  else
    echo "FAIL: $name: $starving lines of someone starving or dead, $living, the stable said to stand in $stands lines; ${over:-?} sides over and ${under:-?} under: ${stone:-?} stone, ${rock:-?} rock, ${bare:-?} bare (the square's ${csteps:-?}: ${cbare:-?} bare); with the rule off ${oover:-?} and ${ounder:-?}: ${obare:-?} bare; its strip: ${sdone:-?} of ${swalls:-?} block columns of wall done, ${swaits:-?} waiting, a footpath over its stone on ${pover:-?} (with --no-stable-rim ${npover:-?}: some), both horses and both carts in it: ${in_it:-?}"
    touch "$TMP/failed"
  fi
}
site "a stable on ground that falls away east of the square" 6 24 stable-box 849.55 830.45 5 &
site "a stable beside the square's own path" 6 24 stable-box 831.5 848.7 3 &
check_stable_wall
wait
# ---- a stable in the wood: a tree rooted beside its level edge is read at its foot
# (--no-stable-rim since 2026-12-13: the rule of that morning is of a stable walled on its own edge, where no
# block is wanted until its ground is made level beside it; walled in a strip of its own, Set_Stable_Rim, its
# wall is planned from the land as it is put down, and "none wanted as it is put down" is no test of a tree)
WOOD="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 832 964 0 --no-paths-beside --no-cart-roads --square-11 --no-stable-rim --stockpile-box 843.7 964.4 6 --stockpile-box 820.3 964.4 2 --stockpile-box 832.4 975.7 0 --stockpile-box 832.4 952.3 4 --stable-box 854 980 6"
for arm in on off; do
  ( $BIN/colony_run $WOOD --days 0.0625 --log-hours 24 --edge-stats $([ $arm = off ] && echo --no-stable-roots) > "$TMP/wood_put.$arm.log" 2>&1 ) &
  ( $BIN/colony_run $WOOD --days 14 --log-hours 24 --edge-stats $([ $arm = off ] && echo --no-stable-roots) > "$TMP/wood.$arm.log" 2>&1 ) &
done
wait
wanted() { grep '^beside the stable:' "$1" | tail -n 1 | sed -n -E 's/.*its walls *([0-9]+) blocks, *([0-9]+) laid.*/\1/p'; }
laid() { grep '^beside the stable:' "$1" | tail -n 1 | sed -n -E 's/.*its walls *([0-9]+) blocks, *([0-9]+) laid.*/\2/p'; }
p_on=$(wanted "$TMP/wood_put.on.log"); p_off=$(wanted "$TMP/wood_put.off.log")
w_on=$(wanted "$TMP/wood.on.log"); l_on=$(laid "$TMP/wood.on.log"); w_off=$(wanted "$TMP/wood.off.log"); l_off=$(laid "$TMP/wood.off.log")
stands=$(grep -c 'the stable: its building and its pen stand' "$TMP/wood.on.log")
living=$(grep '^colony:' "$TMP/wood.on.log" | tail -n 1 | grep -o '[0-9]* living')
broken=$(cat "$TMP"/wood*.log | grep -c 'raised \|refused')
if [ "$broken" = 0 ] && [ "$p_on" = 0 ] && [ "${p_off:-0}" -ge 2 ] && [ "$stands" -gt 0 ] && [ "$living" = "13 living" ] \
   && [ "${w_on:-0}" -gt 0 ] && [ "$l_on" = "$w_on" ] && [ "$l_off" = "$w_off" ] && [ "${w_off:-0}" -gt "$w_on" ]; then
  echo "a stable in the wood, trees rooted beside its level edge: no block of wall wanted as it is put down ($p_off with --no-stable-roots); after fourteen days it stands, thirteen living, all $w_on blocks of its walls laid ($w_off with --no-stable-roots: stone at a level edge beside a tree)"
else
  echo "FAIL: a stable in the wood: blocks of wall wanted as it is put down ${p_on:-?} (0), with --no-stable-roots ${p_off:-?} (2 at the least); after fourteen days said to stand in ${stands:-?} lines, ${living:-?}, its walls ${l_on:-?} of ${w_on:-?} laid, with --no-stable-roots ${l_off:-?} of ${w_off:-?} (all laid, and more than with the rule); $broken lines of a run broken or a box refused"
  touch "$TMP/failed"
fi
[ -e "$TMP/failed" ] && { rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
exit 0
