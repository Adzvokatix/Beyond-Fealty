#!/bin/bash
# A laid path is taken (John, 2026-12-05: "serfs walk along a pathway to get to the forest to cut it down
# instead of taking the path, they take a direct route to the stockpile instead"; Castle.Colony.Set_Path_Pull,
# on by default; --no-path-pull: a way chosen by its time alone, as before).  The tests' colony on a square
# at 45 degrees (840 840), a path ordered on its first morning north from its stockpile along the line its
# foresters walk to the wood (833 842 to 833 872: thirty metres, beside which they walked), eight days, with
# the rule and without.  It fails unless the band walks half as far again or more on a path's own ground
# with the rule as without (colony_run --walk-stats), thirteen live with
# it and nobody is said to be starving.  What it cost the search is said, not held (colony_run --nav-stats).
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/path_pull.sh            (a quarter of a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
for arm in on off; do
  $BIN/colony_run $BAND --later 2 path 833 842 833 872 $([ $arm = off ] && echo --no-path-pull) \
    --days 8 --log-hours 1 --who --walk-stats --nav-stats > "$TMP/$arm.log" 2>&1 &
done
wait
on=$(grep '^walked:' "$TMP/on.log" | sed -n 's/.*; \([0-9]*\) m on a path.*/\1/p')
off=$(grep '^walked:' "$TMP/off.log" | sed -n 's/.*; \([0-9]*\) m on a path.*/\1/p')
all=$(grep '^walked:' "$TMP/on.log" | sed -n 's/^walked: \([0-9]*\) m in all.*/\1/p')
oall=$(grep '^walked:' "$TMP/off.log" | sed -n 's/^walked: \([0-9]*\) m in all.*/\1/p')
starving=$(grep -c 'starving\|has died' "$TMP/on.log")
living=$(grep '^colony:' "$TMP/on.log" | tail -n 1 | grep -o '[0-9]* living')
nav=$(grep '^nav: the colony' "$TMP/on.log" | cut -c6-120); onav=$(grep '^nav: the colony' "$TMP/off.log" | cut -c6-120)
if [ -n "$on" ] && [ -n "$off" ] && [ "$off" -gt 0 ] && [ $((on * 2)) -ge $((off * 3)) ] && [ "$starving" = 0 ] && [ "$living" = "13 living" ]; then
  echo "a laid path is taken: $on m walked on a path's own ground of $all in eight days, $off of $oall with the rule off; thirteen living, nobody said to be starving ($nav; off: $onav)"
  rm -rf "$TMP"; exit 0
fi
echo "FAIL: a laid path's pull: ${on:-?} m on a path's own ground with the rule, ${off:-?} without (half as far again is asked); $starving lines of someone starving or dead, $living"
rm -rf "$TMP"; exit 1
