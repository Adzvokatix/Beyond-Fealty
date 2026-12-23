#!/bin/bash
# A path ordered by the path tool is laid whole (2026-11-27; his "preventing the player from pulling
# paths path terrain too steap that it wont draw on"): the game as it is played (tools/played_before.sh)
# with one line ordered on its second morning as the tool orders it, six days, at three real places
# where a line ordered whole used to be left with metres nobody would ever lay:
#   y1108    1194 1108 -> 1274 1108   eastward up the hillside east of the reference stake: a boulder
#                                     on the line, then bare rock
#   x1260    1260 1076 -> 1260 1104   northward up the same hillside: ground that leaves the straight
#                                     line of its 20 m stretch, and rock
#   stream   1232 1024 -> 1232  980   southward from the square across a stream
# Each fails if the order is refused, if a metre of what was ordered has nothing laid at the end
# (no block column of it footpath or a zone's), if any metre of any path is still to lay, or if
# anyone starved or died (colony_run --path-stats: its last line, "ORDERED LATER").  With the
# tool's line ordered whole (--no-path-cut) the first two fail: that is what the rule is for, and
# the script must go on seeing it (run it so when the rule is touched).
#   tools/path_sites.sh [extra colony_run options]     (about half a minute, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory      OUT=dir   where its logs are kept (else a temporary one)
cd "$(dirname "$0")/.." || exit 1
export BIN=${BIN:-./bin}
OUT=${OUT:-$(mktemp -d)}
mkdir -p "$OUT"
fail=0
site() {  # NAME X0 Y0 X1 Y1 [extra options]
  local name=$1 x0=$2 y0=$3 x1=$4 y1=$5; shift 5
  local log="$OUT/$name.log"
  if ! tools/played_before.sh 6 --later 24 path "$x0" "$y0" "$x1" "$y1" --path-stats "$@" > "$log" 2>&1; then
    echo "FAIL $name: the run did not end well: $(tail -n 1 "$log" | cut -c1-160)"; fail=1; return
  fi
  local said ordered last unlaid todo starving living stops
  said=$(grep '^later, after .*path ' "$log" | head -n 1 | sed 's/^later, after [0-9.]* h: //')
  stops=$(grep '^later, after .*the path stops' "$log" | head -n 1 | sed 's/^later, after [0-9.]* h: //')
  ordered=$(grep '^path-stats after a later path: ORDERED LATER' "$log" | head -n 1 | sed 's/.*stretches, *\([0-9]*\) m:.*/\1/')
  last=$(grep '^path-stats at the end: ORDERED LATER' "$log" | tail -n 1)
  unlaid=$(echo "$last" | sed -n 's/.*metres: *\([0-9]*\) with nothing laid.*/\1/p')
  todo=$(grep '^path-stats at the end: ALL' "$log" | tail -n 1 | sed -n 's/.* \([0-9]*\) to do$/\1/p')
  starving=$(grep -c 'starving\|has died of hunger' "$log")
  living=$(grep '^colony:' "$log" | tail -n 1 | grep -o '[0-9]* living')
  if [ -n "$last" ] && [ "$unlaid" = 0 ] && [ "$todo" = 0 ] && [ "$starving" = 0 ] && [ "$living" = "13 living" ]; then
    echo "ok   $name: $x0 $y0 -> $x1 $y1: ${ordered} m ordered${stops:+ ($stops)}, every metre of it laid, none of any path left to lay, $living"
  else
    echo "FAIL $name: $x0 $y0 -> $x1 $y1: ${said:-no order said}; ${ordered:-0} m ordered, ${unlaid:-?} of them with nothing laid, ${todo:-?} m of path left to lay, $starving lines of starving or dying, ${living:-nobody counted}"
    fail=1
  fi
}
site y1108  1194 1108 1274 1108 "$@"
site x1260  1260 1076 1260 1104 "$@"
site stream 1232 1024 1232 980  "$@"
[ $fail = 0 ] && echo "the three ordered paths: laid whole" || echo "FAILED (the logs: $OUT)"
exit $fail
