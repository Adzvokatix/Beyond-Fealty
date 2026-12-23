#!/bin/bash
# A zone's ground made at its path's height (John, 2026-11-27: "we need to fix the zone height,
# instead of filling in a couple of blocks it brings the entire zone down a block level", and "so
# it doesn't get built under the path when raising it is the preferred method"): the game as it is
# played laid out on the meadow at 1010 890, level ground pocked with dents a row deep, eight days.
# Before the rule four of its six hovels were dug down a row whole (602 to 679 of some 700 block
# columns each, where 21 to 100 would have been filled) and stood a row under their path.
# With the scaffold the sixth hovel starts on day 27. Check for five starts at the old six-day
# mark and all six by day 28. The old stockyard site at 1010 873 is refused. Order a yard north
# of the square after the six plots are picked so its storehouse gets a real survey too.
# Require four raised hovels, all floors level with their laid paths and thirteen survivors
# without starvation. EXTRA=--no-zone-level should leave four hovels one row too low.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
#   tools/level_sites.sh          (about half a minute in release mode, exits 1 on a failure)
#   BIN=dir   another build's bin directory
#   KEEP=dir  the log is kept there
#   EXTRA="options"   more colony_run options
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=${KEEP:-$(mktemp -d)}; mkdir -p "$TMP"
LOG="$TMP/the meadow at 1010 890.log"
"$BIN/colony_run" --seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 \
  --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 \
  --square 1010 890 0 --stockpile-box 1010.4 902.4 0 --later 180 stockyard-box 1000 919 0 \
  --housing-pull 1022.0 890.0 1056.0 890.0 2 --stable-box 996.5 890.0 2 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat \
  $EXTRA --days 8 --log-hours 1 --who --level-stats > "$LOG" 2>&1
status=$?
early=$(awk '/^food: day 26 7\.0 h: .*; housing: / { sub(/^.*; housing: /, ""); print $1 + $3 }' "$LOG")
starving=$(grep -c 'starving\|has died of hunger' "$LOG")
living=$(grep '^colony:' "$LOG" | tail -n 1 | grep -o '[0-9]* living')
hovels=$(grep -c '^  level: hovel' "$LOG")
unraised=$(grep '^  level: ' "$LOG" | grep -c 'would raise')
raised=$(grep -c '^  level: hovel .*the rule: RAISED' "$LOG")
under=$(grep '^  level: hovel' "$LOG" | grep -c 'UNDER its path')
level=$(grep -c '^  level: hovel .*level with its path at its door;' "$LOG")
stable=$(grep -c '^  level: stable: .*level with its path where that is highest;' "$LOG")
store=$(grep -c '^  level: storehouse .*level with its path where that is highest;' "$LOG")
FAIL=0
if [ "$status" = 0 ] && [ "$starving" = 0 ] && [ "$living" = "13 living" ] && [ "${early:-0}" -ge 5 ] \
   && [ "$hovels" -ge 6 ] && [ "$unraised" = 0 ] && [ "$raised" -ge 4 ] && [ "$under" = 0 ] && [ "$level" = "$hovels" ] \
   && [ "$stable" = 1 ] && [ "$store" = 1 ]; then
  echo "On the meadow at 1010 890, $early hovels began by day 26 and $hovels by day 28, with $raised raised. All hovels, the stable and the storehouse are level with their paths. Nobody died or starved."
else
  echo "FAIL (runner exit $status) ${early:-0} hovels begun by day 26. Day 28 floors level with paths include $level of $hovels hovels, $stable of 1 stable and $store of 1 storehouse."
  echo "FAIL: the meadow at 1010 890: $hovels hovels begun, $raised raised, $unraised left under their path that the rule would raise, $under under their path as laid; $starving lines of someone starving, $living"
  FAIL=1
fi
[ -z "$KEEP" ] && rm -rf "$TMP"
exit $FAIL
