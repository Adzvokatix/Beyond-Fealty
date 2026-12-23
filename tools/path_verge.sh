#!/bin/bash
# The ground between a path and a zone beside it is the path's to lay: one rule for every zone (John,
# 2026-12-06: "let's make all building consistant ... the way everything meshes together needs a binding
# doctrine"; Castle.Colony.Set_Path_Verge, on by default; --no-path-verge leaves the strip as it lies;
# docs/conventions/zones_meeting.md).  The tests' colony on a square at 45 degrees (840 840) with its
# stockpile and its stockyard, and, each for itself:
#   a stable put down on the second morning with its building's side to the square's own path, a block
#     column from it, and half a metre further off (a zone put down after the path; his picture of 2026-12-05);
#   a path laid on the second morning along the stockpile's side, 0.85 m from it (a path after the zone);
#   a path laid then along the stockyard's side, 0.85 m from it.
# Each fails unless thirteen live and nobody is said to be starving, and (colony_run --verge-stats) there
# are block columns that are nobody's between a path and a zone beside it, none of them earth still to
# lay at the end (each is path, at its strip's row or a row off it where the path itself steps, or left
# as a bank or for what stands on it), most of them path; and unless, with the rule off (and the
# stable's own rule of 2026-12-05 off), the same columns are counted and none of them is path (the count
# must go on seeing what the rule is for). The narrow stable is checked both without
# the cart apron and with it. With verge laying off, two of the same 364
# columns are trodden with the flare, none without. With the rule on, the
# flared site must cover all 350 columns, including the eleven stepped ones.
# Then the stockpile's site saved a day and a half in, loaded
# and run on: the straight run's state.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/path_verge.sh           (some ten seconds, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d) || exit 1
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
num() { echo "$1" | sed -n "s/.*$2 *\([0-9][0-9]*\) $3.*/\1/p"; }
site() {  # NAME DAYS ORDER...
  local name=$1 days=$2; shift 2
  local apron=0 narrow=no
  if [ "$1" = --narrow ]; then narrow=yes; apron=$2; shift 2; fi
  for arm in on off; do
    $BIN/colony_run $BAND --later "$@" $([ $arm = off ] && echo --no-path-verge --no-stable-verge) \
      --days $days --log-hours 24 --who --verge-stats > "$TMP/$name.$arm.log" 2>&1 || {
        echo "FAIL: $name ($arm) did not finish"
        touch "$TMP/failed"
        return 1
      }
  done
  local L="$TMP/$name.on.log" O="$TMP/$name.off.log" v o cols laid stepped left bank standing ocols olaid ostepped starving living
  # (with the rule off as many columns are counted, or a few more: beside a stable that keeps a strip for its
  # walls, since 2026-12-13, a column of the strip is the wall's or the path's by the ground beyond it as it
  # lies, and with nothing of the verge laid two more of them read as the path's: 239 for 237)
  v=$(grep '^between the paths and the zones' "$L" | tail -n 1)
  o=$(grep '^between the paths and the zones' "$O" | tail -n 1)
  cols=$(num "$v" "metre):" "block columns"); laid=$(num "$v" "nobody.s;" "at their path"); stepped=$(num "$v" "trodden," "trodden off")
  left=$(num "$v" "that row," "earth still"); bank=$(num "$v" "to lay," "left as a bank"); standing=$(num "$v" "a bank," "left for what")
  ocols=$(num "$o" "metre):" "block columns"); olaid=$(num "$o" "nobody.s;" "at their path"); ostepped=$(num "$o" "trodden," "trodden off")
  starving=$(grep -c 'starving\|has died' "$L")
  living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
  if [ "$starving" = 0 ] && [ "$living" = "13 living" ] && [ "${cols:-0}" -gt 0 ] && [ "$left" = 0 ] \
     && [ $((laid + stepped + bank + standing)) = "$cols" ] && [ $((2 * laid)) -gt "$cols" ] \
     && { [ "$narrow" = no ] || [ "$ocols" = 364 ]; } \
     && { [ "$apron" = 0 ] || [ "$cols/$laid/$stepped" = "350/339/11" ]; } \
     && [ "${ocols:-0}" -ge "$cols" ] && [ "$olaid" = "$apron" ] && [ "$ostepped" = 0 ] \
     && [[ $o == *"laid by the rule 0 (the rule is off,"* ]]; then
    local freed; freed=$(grep '^shut in by a cart set down' "$L" | grep -o '[0-9]*$')
    [ -n "$freed" ] && name="$name (${freed} shut in by a cart set down in the stable's yard and stood on ground with a way home: Set_Bed_Free)"
    echo "$name: thirteen living, nobody said to be starving; $cols block columns between a path and a zone beside it: $laid at the path's row and trodden, $stepped trodden a row off it, $bank left as a bank, $standing left for what stands there, none still to lay; with the rule off $ocols columns, $apron of them cart apron, none verge"
  else
    echo "FAIL: $name: $starving lines of someone starving or dead, $living; between a path and a zone ${cols:-?} columns: ${laid:-?} laid, ${stepped:-?} off the row, ${left:-?} still to lay, ${bank:-?} a bank, ${standing:-?} standing; with the rule off ${ocols:-?} columns, ${olaid:-?} laid, ${ostepped:-?} off the row"
    touch "$TMP/failed"
  fi
}
site "a stable put down beside the square's path, a block column from it" 3 --narrow 2 24 stable-box 831.5 848.7 3 &
site "the same narrow strip before carts had a flared entrance" 3 --narrow 0 24 stable-box 831.5 848.7 3 --no-wall-joins &
site "a stable put down beside it, a strip of turf from it" 3 24 stable-box 831.0 849.2 3 &
site "a path laid beside the stockpile" 3 30 path 840.3 829.3 830.9 819.9 &
site "a path laid beside the stockyard" 4 30 path 838.1 853.7 856.7 872.3 &
SITE="--later 30 path 840.3 829.3 830.9 819.9"
( $BIN/colony_run $BAND $SITE --days 3 --log-hours 24 > "$TMP/straight.log" 2>&1 ) &
( $BIN/colony_run $BAND $SITE --days 1.5 --log-hours 24 --save "$TMP/half.castle" > "$TMP/save.log" 2>&1
  $BIN/colony_run --seed 1 --load "$TMP/half.castle" --days 1.5 --log-hours 24 > "$TMP/on.log" 2>&1 ) &
wait
if [ -n "$(grep '^state: ' "$TMP/straight.log")" ] && [ "$(grep '^state: ' "$TMP/on.log")" = "$(grep '^state: ' "$TMP/straight.log")" ]; then
  echo "the stockpile's site saved a day and a half in and run on to the third day: the straight run's state"
else
  echo "FAIL: the stockpile's site saved a day and a half in does not run on to the straight run's state: $(grep 'load failed\|^state: ' "$TMP/on.log" | head -n 1 | cut -c1-100)"
  touch "$TMP/failed"
fi
[ -e "$TMP/failed" ] && { echo "Path verge logs in $TMP" >&2; exit 1; }
rm -rf "$TMP"
exit 0
