#!/bin/bash
# The ground between a stable and a path beside it (John, 2026-12-05, of a stable whose building stands
# along the square's own path: "in the photo you can see a gap between the stables and the pathway";
# Castle.Colony.Set_Stable_Verge, on by default; --no-stable-verge leaves the strip as it lies).  The
# tests' colony on a square at 45 degrees (840 840), a stable put down on its second morning north-west
# of it with its building's side to the square's own path, two ways: as near as a box is taken there
# (a block column of turf between them) and half a metre further off (a strip of turf with a bush on
# it); two and a half days each.  Each fails unless the stable stands, thirteen live, nobody is said to
# be starving, and (colony_run --stable-stats) there are block columns that are nobody's within a metre
# of its sides and back with a path beyond, every one of them at that path's row and trodden or paved but those
# left as a bank; and unless, with the rule off, the same columns are counted and none of them is
# (the count must go on seeing what the rule is for).
# Since 2026-12-06 the one rule for every zone (Set_Path_Verge, tools/path_verge.sh) makes this strip with
# the path's own laying, and the stable's rule stands down while that is on: both arms here are run with
# --no-path-verge, so this goes on proving the game of 2026-12-05 that switch gives.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/stable_verge.sh         (a few seconds, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
site() {  # NAME X Y
  local name=$1 x=$2 y=$3 on off
  for arm in on off; do
    # (--no-stable-rim since 2026-12-13: this is the stable's own rule of 2026-12-05, which stands down in the
    # game as it is, the path's verge being the one rule, Set_Path_Verge; it is run here as it then was, the
    # stable against its path.  With a strip for its walls the columns it would tread are its wall's.)
    $BIN/colony_run $BAND --later 24 stable-box $x $y 3 --no-path-verge --no-stable-rim $([ $arm = off ] && echo --no-stable-verge) \
      --days 2.5 --log-hours 1 --who --stable-stats > "$TMP/$name.$arm.log" 2>&1
  done
  local L="$TMP/$name.on.log" O="$TMP/$name.off.log"
  local v cols laid bank ocols olaid stands starving living
  v=$(grep '^between the stable and a path beside it' "$L" | tail -n 1)
  cols=$(echo "$v" | sed -n 's/.*: \([0-9]*\) block columns.*/\1/p')
  laid=$(echo "$v" | sed -n 's/.*nobody.s, \([0-9]*\) of them.*/\1/p')
  bank=$(echo "$v" | sed -n 's/.*trodden or paved, \([0-9]*\) left as a bank.*/\1/p')
  v=$(grep '^between the stable and a path beside it' "$O" | tail -n 1)
  ocols=$(echo "$v" | sed -n 's/.*: \([0-9]*\) block columns.*/\1/p')
  olaid=$(echo "$v" | sed -n 's/.*nobody.s, \([0-9]*\) of them.*/\1/p')
  stands=$(grep '^the stable: ' "$L" | tail -n 1 | grep -c 'its building and its pen stand')
  starving=$(grep -c 'starving\|has died' "$L")
  living=$(grep '^colony:' "$L" | tail -n 1 | grep -o '[0-9]* living')
  if [ "$stands" = 1 ] && [ "$starving" = 0 ] && [ "$living" = "13 living" ] && [ "${cols:-0}" -gt 0 ] \
     && [ $((laid + bank)) = "$cols" ] && [ "$laid" -gt 0 ] && [ "$ocols" = "$cols" ] && [ "$olaid" = 0 ]; then
    echo "$name: the stable stands, thirteen living, nobody said to be starving; $cols block columns between it and the path beside it, $laid at the path's row and trodden or paved, $bank left as a bank; with the rule off none of the $ocols"
  else
    echo "FAIL: $name: stands $stands, $starving lines of someone starving or dead, $living; between it and the path ${cols:-?} columns, ${laid:-?} laid, ${bank:-?} a bank; with the rule off ${olaid:-?} of ${ocols:-?}"
    touch "$TMP/failed"
  fi
}
site "its side a block column from the square's path" 831.5 848.7 &
site "its side a strip of turf from it" 831.0 849.2 &
wait
[ -e "$TMP/failed" ] && { rm -rf "$TMP"; exit 1; }
rm -rf "$TMP"
exit 0
