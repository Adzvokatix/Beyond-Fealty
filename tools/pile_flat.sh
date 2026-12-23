#!/bin/bash
# A stockpile is made one level by default (the night of 2026-12-11, the third piece of his word of that day,
# "The stockpiles are to be flattened now": the one-level rule of 2026-11-23, mended that day and its banks
# walled in stone, turned on by default; Castle.Colony.Set_Pile_Flat, --no-pile-flat: stepped, each place made
# level by itself, as from the afternoon of 2026-11-23 to that night; --pile-flat is still taken; the switch is
# saved, blob 73; docs/conventions/stores.md, the entry of that night; docs/systems/colony.md, "A stockpile is
# one level").  Every run here says no option but where said.
#
# **Its ground is made level by the band** (his answer of the same night: "Nothing ever gets built on a click,
# serfs always build everything. It gets built the same way roads do, or the square."; Castle.Colony.
# Set_Pile_Labour, on by default, --no-pile-labour: made one level in the instant it is put down, by nobody, as
# it was first built that day; saved, blob 74; docs/conventions/stores.md, the entry of that night).
#
# The tests' colony (thirteen with jobs) and the game as it is played:
# a. east of the square of the played game (tools/pile_ring.sh's stockpile, 1250 1050, cut seven blocks into
#    the land and filled three; until the evening of 2026-12-11 the one north of the square, refused since:
#    part f), 14 days: it fails unless nothing of its ground is moved as it is put down (its line says "to be
#    made one level by the band", with blocks to move: 3,985), the band makes it level within the first day
#    (the runner says when: 11.9 h), by the end nothing of it is left to make by the band's own count and by
#    the rule's reading of each block column (colony_run --flat-scan), the blocks the band's bouts moved are
#    those the put-down said were to move, no block of any stockpile's ground was moved by nobody, its places
#    lie at one row, every block of its walls is laid and no side of its ground more than a block off the land
#    beside shows earth (--wall-stats, --edge-stats), and thirteen live.
# a2. the same with --no-pile-labour: it fails unless it is made one level as it is put down (the line of
#    before, the same blocks moved, by nobody), the band has no bout at it, and thirteen live.
# b. the same with --no-pile-flat: it fails unless no line says it was made one level, its places lie at more
#    than one row (each place by itself), and thirteen live.
# c. the game as it is played (tools/today_run.sh), three days: its far stockpile, put down on the third morning
#    on level ground, is made one level with no block moved (nothing of it is the band's to make).
# d. saved and run on to the second day, each to its own straight run's state: by default with its ground part
#    made (the first rebuild at which the save's own scan says a tenth of it or
#    more is made and a tenth or more still to make), loaded with --no-pile-labour said: the save's switch rules, not the command
#    line's (were the switch not saved the run would go on with nobody making its ground, and part from the
#    straight run); with --no-pile-labour and with --no-pile-flat half a day in, each loaded with no option.
#    (Of the --no-pile-flat one, on the build before that switch was saved, 11e74ec, loaded with --pile-flat:
#    b070deb8a43804fa for 241e68fe0dab2bf1.)
# e. the stockpile tool's put-down (the player's order: colony_run --later H stockpile-box) on ground too steep
#    for it, south of the square on the meadow at 1010 890, an hour in: refused, and the refusal says so (his
#    refusal of 2026-11-23, asked of a stockpile to be made one level since 2026-12-11); and with
#    --no-steep-refuse the same order puts it down, to be made one level (a fill of seven blocks).
# f. a stockpile north of the square, where the land rises three and a half metres across its box: refused,
#    and the refusal says so (Set_Pile_Fall, on since his word of the evening of 2026-12-11: "it's fine if they
#    get deined ... We aren't going to limit the player more than the elevation"); and with --no-pile-fall the
#    same order puts it down, to be made one level (a cut of eleven blocks).
# g. a square in the wood (832 964, the square of eleven its four stockpiles were laid out round, one against
#    each side, twenty-five trees standing in them), 3 days: it fails unless all four are put down, trees stand
#    in them at the start, and by the end none is left to take out, each of the four is made with nothing of
#    its ground left to make by the band's count and nothing to move or waiting for a tree by the rule's
#    reading, no block was moved by nobody, and thirteen live; and unless the same run saved with some of
#    those trees taken out and some still standing (the first rebuild at which
#    the save's own count says so; their ground still to make) and loaded runs on to the straight run's state.
# Nothing here measures what it does to the band: only that the stockpile is made level by the band and walled,
# in an instant without that rule, stepped without the one-level rule, and that a run loaded goes on by the
# rules it was saved under.
#   tools/pile_flat.sh       (about a minute, release; exits 1 on a failure)
#   CASTLE_SITE_JOBS=4   maps to run concurrently within this script
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
source tools/site_runs.sh || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d) || exit 1
FAIL=0
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
NORTH="--square 1222 1050 0 --stockpile-box 1250 1050 6"       # (east of the square since 2026-12-11: above)
FALLS="--square 1222 1050 0 --later 1 stockpile-box 1222 1069.5 0"
STEEP="--square 1010 890 0 --later 1 stockpile-box 1010.4 876.3 4"
WOOD="--square 832 964 0 --no-paths-beside --no-cart-roads --square-11 --stockpile-box 843.7 964.4 6 --stockpile-box 820.3 964.4 2 --stockpile-box 832.4 975.7 0 --stockpile-box 832.4 952.3 4"
STATS="--log-hours 24 --who --flat-scan --edge-stats --wall-stats --box-stats"

run_site flat       $BIN/colony_run $BAND $NORTH --days 14 $STATS
run_site once       $BIN/colony_run $BAND $NORTH --no-pile-labour --days 14 $STATS
run_site stepped    $BIN/colony_run $BAND $NORTH --no-pile-flat --days 14 $STATS
run_site today      env BIN=$BIN tools/today_run.sh 3
run_site straight   $BIN/colony_run $BAND $NORTH --days 2 --log-hours 24
run_site straight1  $BIN/colony_run $BAND $NORTH --no-pile-labour --days 2 --log-hours 24
run_site straight0  $BIN/colony_run $BAND $NORTH --no-pile-flat --days 2 --log-hours 24
run_site ground     $BIN/colony_run $BAND $NORTH --days 2 --log-hours 24 --until-pile-ground --save "$TMP/part.castle"
run_site save1      $BIN/colony_run $BAND $NORTH --no-pile-labour --days 0.5 --log-hours 24 --save "$TMP/once.castle"
run_site save0      $BIN/colony_run $BAND $NORTH --no-pile-flat --days 0.5 --log-hours 24 --save "$TMP/stepped.castle"
run_site steep      $BIN/colony_run $BAND $STEEP --days 0.0625 --log-hours 24
run_site steep_off  $BIN/colony_run $BAND $STEEP --no-steep-refuse --days 0.0625 --log-hours 24
run_site falls      $BIN/colony_run $BAND $FALLS --days 0.0625 --log-hours 24
run_site falls_off  $BIN/colony_run $BAND $FALLS --no-pile-fall --days 0.0625 --log-hours 24
run_site wood       $BIN/colony_run $BAND $WOOD --days 3 --log-hours 24 --box-stats --flat-scan
run_site clearing   $BIN/colony_run $BAND $WOOD --days 3 --log-hours 24 --until-pile-clearing --save "$TMP/wood.castle"
wait_sites
run_site on1        $BIN/colony_run --seed 1 --load "$TMP/once.castle" --days 1.5 --log-hours 24
run_site on0        $BIN/colony_run --seed 1 --load "$TMP/stepped.castle" --days 1.5 --log-hours 24
AT=$(awk '/^ground checkpoint:/ {print $3;exit}' "$TMP/ground.log")
WAT=$(awk '/^clearing checkpoint:/ {print $3;exit}' "$TMP/clearing.log")
if [ -n "$AT" ]; then
  left=$(awk -v at="$AT" 'BEGIN {printf "%.12f", 2 - at / 1440}')
  run_site on $BIN/colony_run --seed 1 --no-pile-labour --load "$TMP/part.castle" --days "$left" --log-hours 24
fi
if [ -n "$WAT" ]; then
  left=$(awk -v at="$WAT" 'BEGIN {printf "%.12f", 3 - at / 1440}')
  run_site wood_on $BIN/colony_run --seed 1 --load "$TMP/wood.castle" --days "$left" --log-hours 24 --box-stats --flat-scan
fi
wait_sites

broken() { grep -c '^exit \|raised \|load failed' "$1"; }
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
num() { echo "$1" | sed -n "s/.*$2 *\([0-9][0-9]*\) $3.*/\1/p"; }
made() { grep 'stockpile made one level' "$1" | head -n 1; }
moved() { made "$1" | sed -n 's/.*, \([0-9][0-9]*\) blocks moved.*/\1/p'; }
planned() { grep 'stockpile to be made one level by the band' "$1" | head -n 1; }      # (its line where the band is to make it)
to_move() { planned "$1" | sed -n 's/.*, \([0-9][0-9]*\) blocks to move in.*/\1/p'; }
made_at() { grep "a stockpile's ground is made level by the band" "$1" | head -n 1 | sed -n 's/^after \([0-9.]*\) h:.*/\1/p'; }
band_line() { grep '^flat scan: the band made' "$1" | tail -n 1; }
band_blocks() { band_line "$1" | sed -n 's/.*ground level ( *\([0-9]*\) blocks).*/\1/p'; }
band_bouts() { band_line "$1" | sed -n 's/.*blocks) in *\([0-9]*\) bouts.*/\1/p'; }
by_nobody() { band_line "$1" | sed -n 's/.*moved by nobody: *\([0-9]*\) blocks.*/\1/p'; }
left_line() { grep "^flat scan: zone [0-9]*, the band's:" "$1" | tail -n 1; }
left_cols() { left_line "$1" | sed -n "s/.*the band's: *\([0-9]*\) block columns.*/\1/p"; }
still() { grep "by the rule's own reading" "$1" | tail -n 1 | sed -n 's/.*at its level, *\([0-9]*\) to move still.*/\1/p'; }
places() { grep '^flat scan: zone [0-9]*, its places:' "$1" | tail -n 1; }
rows() { places "$1" | sed -n 's/.* at \([0-9][0-9]*\) rows,.*/\1/p'; }
edge() { grep '^at the edge of a stockpile' "$1" | tail -n 1; }
walls_end() { grep '^walls at the end: stockpile' "$1" | tail -n 1; }
sides() { echo $(( $(num "$1" "its own;" "with the land") + $(num "$1" "block over," "more than a block under") )); }
bare() { num "$1" "boards," "bare earth"; }
w_blocks() { num "$1" "m:" "blocks of stone"; }
w_left() { num "$1" "laid," "still to lay"; }
state() { grep '^state:' "$1" | awk '{print $2}'; }

# ---- a. made level by the band and walled, by default
L="$TMP/flat.log"; e=$(edge "$L"); w=$(walls_end "$L"); at=$(made_at "$L")
if [ "$(broken "$L")" = 0 ] && [ -z "$(made "$L")" ] && [ -n "$(to_move "$L")" ] && [ "$(to_move "$L")" -gt 0 ] \
   && [ -n "$at" ] && [ "$(echo "$at <= 24" | bc)" = 1 ] \
   && [ "$(band_blocks "$L")" = "$(to_move "$L")" ] && [ "$(by_nobody "$L")" = 0 ] \
   && [ "$(left_cols "$L")" = 0 ] && left_line "$L" | grep -q '; made$' && [ "$(still "$L")" = 0 ] && [ "$(rows "$L")" = 1 ] \
   && [ -n "$(w_blocks "$w")" ] && [ "$(w_blocks "$w")" -gt 0 ] && [ "$(w_left "$w")" = 0 ] \
   && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] && [ "$(living "$L")" = "13 living" ]; then
  echo "east of the square, by default, 14 days: nothing of its ground moved as it was put down ($(to_move "$L") blocks to move: $(planned "$L" | sed -n 's/.*\(the deepest cut [0-9]* blocks, the highest fill [0-9]*\).*/\1/p')); made level by the band after $at h, $(band_blocks "$L") blocks in $(band_bouts "$L") bouts, none by nobody; nothing of it left to make; its places at one row ($(places "$L" | sed 's/^flat scan: zone [0-9]*, its places: *//')); all $(w_blocks "$w") blocks of its walls laid, none of its $(sides "$e") sides off the land beside more than a block bare earth; thirteen living"
else
  echo "FAIL: east of the square, by default, 14 days: put down '$(planned "$L" | cut -c1-200)$(made "$L" | cut -c1-120)' (to be made one level by the band, with blocks to move); made level after ${at:-never} h (within 24); '$(band_line "$L" | cut -c1-200)' (the blocks that were to move, none by nobody); '$(left_line "$L")' (0, made); $(still "$L") to move still by the rule's reading (0); its places: '$(places "$L")' (one row); walls: '${w:-none}' (all laid); edge: '${e:-none}' (none bare); $(living "$L"); $(broken "$L") broken"
  FAIL=1
fi

# ---- a2. in an instant, by nobody, with --no-pile-labour
O="$TMP/once.log"
if [ "$(broken "$O")" = 0 ] && [ -z "$(planned "$O")" ] && [ -n "$(moved "$O")" ] && [ "$(moved "$O")" = "$(to_move "$L")" ] \
   && [ "$(band_bouts "$O")" = 0 ] && [ "$(by_nobody "$O")" = "$(moved "$O")" ] && [ -z "$(made_at "$O")" ] \
   && [ "$(rows "$O")" = 1 ] && [ "$(living "$O")" = "13 living" ]; then
  echo "the same with --no-pile-labour: made one level as it was put down ($(moved "$O") blocks moved, the same, by nobody), no bout of the band's at it; thirteen living"
else
  echo "FAIL: the same with --no-pile-labour: '$(made "$O" | cut -c1-160)$(planned "$O" | cut -c1-80)' (made one level as it was put down, $(to_move "$L") blocks); '$(band_line "$O" | cut -c1-220)' (no bout, those blocks by nobody); $(living "$O"); $(broken "$O") broken"
  FAIL=1
fi

# ---- b. stepped with --no-pile-flat
L="$TMP/stepped.log"
if [ "$(broken "$L")" = 0 ] && [ -z "$(made "$L")" ] && [ -n "$(rows "$L")" ] && [ "$(rows "$L")" -gt 1 ] \
   && [ "$(living "$L")" = "13 living" ]; then
  echo "the same with --no-pile-flat: not made one level, its places at $(rows "$L") rows ($(places "$L" | sed 's/^flat scan: zone [0-9]*, its places: *//')), each place by itself; thirteen living"
else
  echo "FAIL: the same with --no-pile-flat: '$(made "$L" | cut -c1-120)' (no line), its places: '$(places "$L")' (more than one row); $(living "$L"); $(broken "$L") broken"
  FAIL=1
fi

# ---- c. the game as it is played: its far stockpile on level ground
L="$TMP/today.log"
if [ "$(broken "$L")" = 0 ] && [ "$(grep -c 'stockpile made one level' "$L")" = 1 ] && [ "$(moved "$L")" = 0 ] \
   && made "$L" | grep -q '^later, after 55.0 h: '; then
  echo "the game as it is played, 3 days: its far stockpile made one level as it was put down on the third morning, no block moved ($(made "$L" | sed -n 's/.*its things lie at \([0-9.]* m\).*/\1/p'))"
else
  echo "FAIL: the game as it is played, 3 days: '$(made "$L" | cut -c1-160)' (its far stockpile made one level after 55 h, 0 blocks moved); $(broken "$L") broken"
  FAIL=1
fi

# ---- d. saved and run on
# The saved switch must override --no-pile-labour. Check the actual
# scan against the initial plan, independently of the stop signal.
PART=$(left_cols "$TMP/ground.log")
total=$(planned "$TMP/flat.log" | sed -n 's/.*blocks to move in *\([0-9]*\) block columns.*/\1/p')
want=$(state "$TMP/straight.log"); got=$(state "$TMP/on.log" 2>/dev/null)
if [ -n "$AT" ] && [ -n "$PART" ] && [ "${total:-0}" -gt 0 ] && [ $((PART * 10)) -ge "$total" ] \
   && [ $(((total - PART) * 10)) -ge "$total" ] && [ "$(broken "$TMP/ground.log")" = 0 ] \
   && [ "$(broken "$TMP/on.log")" = 0 ] && [ -n "$want" ] && [ "$got" = "$want" ]; then
  echo "saved at $AT s with its ground part made ($PART of $total block columns still to make), loaded with --no-pile-labour said and run on to the second day: the straight run's state ($want)"
else
  echo "FAIL: saved with its ground part made (at ${AT:-no checkpoint} s with ${PART:-?} of ${total:-?} columns left), loaded with --no-pile-labour said and run on: state ${got:-none}, the straight run's ${want:-none}"
  FAIL=1
fi
for arm in 1 0; do
  want=$(state "$TMP/straight$arm.log"); got=$(state "$TMP/on$arm.log")
  what=$([ "$arm" = 1 ] && echo "with --no-pile-labour" || echo "with --no-pile-flat")
  if [ "$(broken "$TMP/save$arm.log")" = 0 ] && [ "$(broken "$TMP/on$arm.log")" = 0 ] && [ -n "$want" ] && [ "$got" = "$want" ]; then
    echo "saved half a day in $what, loaded with no option and run on to the second day: its own straight run's state ($want)"
  else
    echo "FAIL: saved half a day in $what, loaded with no option and run on: state ${got:-none}, its straight run's ${want:-none}"
    FAIL=1
  fi
done

# ---- e. the tool's put-down on ground too steep
L="$TMP/steep.log"; O="$TMP/steep_off.log"
said=$(grep 'stockpile refused' "$L" | head -n 1 | sed 's/^later, after [0-9.]* h: //')
if [ "$(broken "$L")" = 0 ] && echo "$said" | grep -q '^stockpile refused: the ground is too steep for a stockpile there' \
   && [ "$(grep -c 'stockpile put down' "$L")" = 0 ] && [ "$(broken "$O")" = 0 ] \
   && [ "$(grep -c 'stockpile put down' "$O")" = 1 ] && [ "$(grep -c 'stockpile to be made one level by the band' "$O")" = 1 ]; then
  echo "the stockpile tool's put-down on ground too steep, by default: \"$said\"; with --no-steep-refuse put down, to be made one level by the band ($(to_move "$O") blocks to move)"
else
  echo "FAIL: the stockpile tool's put-down on ground too steep: '${said:-not refused}' (refused, the ground too steep); with --no-steep-refuse $(grep -c 'stockpile put down' "$O") put down, $(grep -c 'stockpile to be made one level by the band' "$O") to be made one level by the band (one each); $(broken "$L") and $(broken "$O") broken"
  FAIL=1
fi

# ---- f. the tool's put-down on ground that rises and falls more than three metres across it
L="$TMP/falls.log"; O="$TMP/falls_off.log"
said=$(grep 'stockpile refused' "$L" | head -n 1 | sed 's/^later, after [0-9.]* h: //')
if [ "$(broken "$L")" = 0 ] && echo "$said" | grep -q '^stockpile refused: its ground rises and falls more than three metres across it' \
   && [ "$(grep -c 'stockpile put down' "$L")" = 0 ] && [ "$(broken "$O")" = 0 ] \
   && [ "$(grep -c 'stockpile put down' "$O")" = 1 ] && [ "$(grep -c 'stockpile to be made one level by the band' "$O")" = 1 ]; then
  echo "the stockpile tool's put-down north of the square, by default: \"$said\"; with --no-pile-fall put down, to be made one level by the band ($(planned "$O" | sed -n 's/.*\(the deepest cut [0-9]* blocks\).*/\1/p'))"
else
  echo "FAIL: the stockpile tool's put-down north of the square: '${said:-not refused}' (refused, its ground rises and falls more than three metres); with --no-pile-fall $(grep -c 'stockpile put down' "$O") put down, $(grep -c 'stockpile to be made one level by the band' "$O") to be made one level by the band (1 and 1); $(broken "$L") and $(broken "$O") broken"
  FAIL=1
fi

# ---- g. four stockpiles with trees in them, in the wood
L="$TMP/wood.log"; O="$TMP/wood_on.log"
trees() { grep "box at the $2:.*trees or stumps still to take out" "$1" | tail -n 1 | sed 's/.*: *\([0-9]*\) trees or stumps.*/\1/'; }
put=$(grep -c 'stockpile put down' "$L")
made_n=$(grep "^flat scan: zone [0-9]*, the band's: *0 block columns of its ground still to make level; made$" "$L" | grep -c "")
still_n=$(grep "by the rule's own reading" "$L" | sed -n 's/.*at its level, *\([0-9]*\) to move still, *\([0-9]*\) waiting for a tree.*/\1 \2/p' | awk '{n += $1 + $2} END {print n + 0}')
S="$TMP/clearing.log"
t=$(trees "$S" end)
part_left=$(grep "^flat scan: zone [0-9]*, the band's:" "$S" 2>/dev/null | sed -n "s/.*the band's: *\([0-9]*\) block columns.*/\1/p" | awk '{n += $1} END {print n + 0}')
want=$(state "$L"); got=$(state "$O" 2>/dev/null)
if [ "$(broken "$L")" = 0 ] && [ "$put" = 4 ] && [ -n "$(trees "$L" start)" ] && [ "$(trees "$L" start)" -ge 10 ] && [ "$(trees "$L" end)" = 0 ] \
   && [ "$made_n" = 4 ] && [ "$still_n" = 0 ] && [ "$(by_nobody "$L")" = 0 ] && [ -n "$(band_blocks "$L")" ] && [ "$(band_blocks "$L")" -gt 0 ] \
   && [ "$(living "$L")" = "13 living" ]; then
  echo "a square in the wood, four stockpiles with $(trees "$L" start) trees standing in them, 3 days: none left to take out, all four made level by the band ($(band_blocks "$L") blocks in $(band_bouts "$L") bouts, none by nobody), nothing of their ground to move or waiting for a tree; thirteen living"
else
  echo "FAIL: a square in the wood: $put stockpiles put down (4), $(trees "$L" start) trees standing in them at the start (ten or more), $(trees "$L" end) at the end (0); $made_n made with nothing left (4), $still_n block columns to move or waiting for a tree (0); '$(band_line "$L" | cut -c1-200)' (some blocks, none by nobody); $(living "$L"); $(broken "$L") broken"
  FAIL=1
fi
if [ -n "$WAT" ] && [ "${t:-0}" -gt 0 ] && [ "$t" -lt "$(trees "$L" start)" ] \
   && [ "$(broken "$S")" = 0 ] && [ "$(broken "$O")" = 0 ] && [ -n "$want" ] && [ "$got" = "$want" ] && [ "$part_left" -gt 0 ]; then
  echo "the same saved at $WAT s ($(trees "$S" end) of its $(trees "$L" start) trees or stumps still in them, $part_left block columns of their ground still to make), loaded and run on to the third day: the straight run's state ($want)"
else
  echo "FAIL: the same saved with some of its trees taken out and some standing (at ${WAT:-no checkpoint} s with ${t:-?} trees left; $part_left block columns still to make: some), loaded and run on: state ${got:-none}, the straight run's ${want:-none}"
  FAIL=1
fi

rm -rf "$TMP"
exit $FAIL
