#!/bin/bash
# A stair's landing is level (Castle.Colony.Set_Stair_Landing, --no-stair-landing; the rule set of
# 2026-12-12, rule 5: docs/conventions/zones_meeting.md).  John, 2026-12-12: "I noticed that if a pathway
# rises .25m in front of a stair then the stair is uneven the landing need to be level".
#
# A path is laid to its own line and steps a block wherever the land does.  A way from a door, and a stair
# of the square, are made a block column at a time to the path's top beyond them: where the path stepped
# within their width, half the stair had a step more than the other half.  With the rule the path's own
# block columns before a way (across its width, a path's width out) are cut to the lowest row any of them
# lies at, when the way is made and when a metre is laid before it; and the quarter metres of the square's
# path before a stair of the square are one landing of stone at the lowest row any of them lies at, laid by
# whoever builds its walls.
#
# Counted by `colony_run --stair-stats` (the ways from a door to its path and the square's stairs, each with
# its path laid before it; those that land on a path not at one row across their width) and, of squares
# founded alone, by the square scan's line "where a stair lands".
#
#   1. the game as it is played, 41 days: nine ways or more, none uneven, thirteen living; with
#      --no-stair-landing some are (4 of 9 when written);
#   2. the same with a second line of housing pulled up the hillside east of the square on its twentieth
#      day (hour 468). At days 34 and 35 every uneven approach must belong to an ungraded lot.
#      Resume the work and require all fourteen level at 41 days. The control must still find uneven landings.
#   3. the game as it was played until 2026-12-09, 41 days (a square of eleven metres on rising ground with
#      three stairs): none uneven, none of the square's; without the rule some are, one of the square's
#      among them (6 of 11, 1 of the square's 3);
#   4. squares founded alone on a grid within 140 m of 800 900 (thirty-six of them, twenty-two stairs):
#      some stairs stand against a path that is not at one row as it is laid (5), none once their walls are
#      whole, nothing of their walls left to build; without the rule as many as were (5).
#
#   tools/stair_landing.sh       (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
export BIN
TMP=$(mktemp -d)
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }

( tools/today_run.sh 41 --stair-stats > "$TMP/today_on.log" 2>&1 || echo "exit $?" >> "$TMP/today_on.log" ) &
( tools/today_run.sh 41 --stair-stats --no-stair-landing > "$TMP/today_off.log" 2>&1 || echo "exit $?" >> "$TMP/today_off.log" ) &
(
  tools/today_run.sh 34 --later 468 housing-pull 1270 1050 1304 1050 2 --stair-stats --level-stats --sheer-stats \
    --save "$TMP/hill.castle" > "$TMP/hill_work.log" 2>&1 &&
    "$BIN/colony_run" --seed 1 --load "$TMP/hill.castle" --days 1 --stair-stats --level-stats --sheer-stats \
      --save "$TMP/next.castle" > "$TMP/hill_next.log" 2>&1 &&
    "$BIN/colony_run" --seed 1 --load "$TMP/next.castle" --days 6 --log-hours 24 --stair-stats \
      > "$TMP/hill_on.log" 2>&1 || echo "exit $?" >> "$TMP/hill_on.log"
) &
( tools/today_run.sh 41 --later 468 housing-pull 1270 1050 1304 1050 2 --stair-stats --no-stair-landing > "$TMP/hill_off.log" 2>&1 || echo "exit $?" >> "$TMP/hill_off.log" ) &
( tools/played_before.sh 41 --stair-stats > "$TMP/before_on.log" 2>&1 || echo "exit $?" >> "$TMP/before_on.log" ) &
( tools/played_before.sh 41 --stair-stats --no-stair-landing > "$TMP/before_off.log" 2>&1 || echo "exit $?" >> "$TMP/before_off.log" ) &
( $BIN/colony_run --seed 1 --stake 800 900 --square-scan 140 28 > "$TMP/scan_on.log" 2>&1 || echo "exit $?" >> "$TMP/scan_on.log" ) &
( $BIN/colony_run --seed 1 --stake 800 900 --square-scan 140 28 --no-stair-landing > "$TMP/scan_off.log" 2>&1 || echo "exit $?" >> "$TMP/scan_off.log" ) &
wait

# "stairs at the end: N ways ...; S of them a stair ...; U land on a path that does not lie at one row
#  across their width, K of those a stair (the most M blocks); of the square's A stairs B so"
ways()   { grep -a '^stairs at the end:' "$1" | sed 's/^stairs at the end: *\([0-9]*\) ways.*/\1/'; }
uneven() { grep -a '^stairs at the end:' "$1" | sed 's/.*; *\([0-9]*\) land on a path that does not lie at one row.*/\1/'; }
sq_all() { grep -a '^stairs at the end:' "$1" | sed "s/.*of the square's *\([0-9]*\) stairs *\([0-9]*\) so.*/\1/"; }
sq_bad() { grep -a '^stairs at the end:' "$1" | sed "s/.*of the square's *\([0-9]*\) stairs *\([0-9]*\) so.*/\2/"; }
living() { grep -a '^colony:' "$1" | tail -n 1 | sed 's/.* \([0-9]*\) living.*/\1/'; }

played() {      # NAME LOG_ON LOG_OFF WAYS_LEAST
  local name=$1 on=$2 off=$3 least=$4
  if grep -aq '^exit ' "$on" || grep -aq '^exit ' "$off"; then fail "$name: a run did not end well"; return; fi
  local w=$(ways "$on") u=$(uneven "$on") wo=$(ways "$off") uo=$(uneven "$off") l=$(living "$on")
  if [ -z "$w" ] || [ -z "$u" ] || [ -z "$uo" ]; then fail "$name: no count of its stairs"; return; fi
  [ "$w" -ge "$least" ] || fail "$name: $w ways with their path laid, fewer than $least"
  [ "$u" -eq 0 ] || fail "$name: $u of $w ways land on a path that is not at one row across their width"
  [ "$uo" -ge 1 ] || fail "$name: with --no-stair-landing none of $wo ways is uneven (the count sees nothing of what the rule is for)"
  [ "$l" = 13 ] || fail "$name: $l living"
  echo "$name: $w ways from a door to its path or stairs of the square, none on a path that is not at one row across its width; with --no-stair-landing $uo of $wo are; $l living"
}
played "the game as it is played, 41 days" "$TMP/today_on.log" "$TMP/today_off.log" 9
# Stair_Landings includes the path in front of a reserved pad even
# before the builder arrives. Account for every uneven width using
# the independent door survey. No completed approach may be uneven.
# The crew can be on the facing wall when the first save is taken.
# Match the stages to the pad survey, then check again a day later.
check_graded() {
  local log=$1 day=$2 minimum=$3
  awk -v ways="$(ways "$log")" -v uneven="$(uneven "$log")" -v minimum="$minimum" '
    /^sites at the end:/ { graded = $5; ground = $11; surveys++ }
    /^  level: hovel / {
      if (!match($0, /; as laid [0-9]+\/[0-9]+\/[0-9]+ \(4 of 4 laid\)/)) exit 1
      split(substr($0, RSTART+10, RLENGTH-10), a, /[\/ ]/)
      if ($4 == "(GROUND,") {
        if (a[1] != a[3]) pending++
      } else {
        if (a[1] != a[3]) bad++
        ready++
      }
      homes++
    }
    END {
      if (ways != 14 || homes != 13 || surveys != 1 || ready < minimum || ready != graded ||
          ground + graded != homes || bad || uneven == "" || uneven != pending+0) exit 1
    }
  ' "$log" || fail "day $day uphill: uneven completed doorway, missing survey or fewer than $minimum graded sites"
}
check_graded "$TMP/hill_work.log" 34 11
check_graded "$TMP/hill_next.log" 35 12
grep -q '^housing: 13 standing, 0 being built' "$TMP/hill_on.log" || fail "day 41 uphill: houses still unfinished"
played "with a second line of housing up the hillside, saved at 34 days and finished at 41" "$TMP/hill_on.log" "$TMP/hill_off.log" 14
played "the game as it was played until 2026-12-09, 41 days" "$TMP/before_on.log" "$TMP/before_off.log" 11
if ! grep -aq '^exit ' "$TMP/before_on.log" && ! grep -aq '^exit ' "$TMP/before_off.log"; then
  a=$(sq_all "$TMP/before_on.log"); b=$(sq_bad "$TMP/before_on.log"); bo=$(sq_bad "$TMP/before_off.log")
  { [ -n "$a" ] && [ "$a" -ge 1 ] && [ "$b" -eq 0 ]; } || fail "the game as it was played: of its square's $a stairs $b uneven"
  [ -n "$bo" ] && [ "$bo" -ge 1 ] || fail "the game as it was played, --no-stair-landing: none of its square's stairs is uneven"
  echo "  of its square's $a stairs none; with --no-stair-landing $bo"
fi

# "square scan, where a stair lands: of N stairs U stand against a path that does not lie at one row across
#  their width as it is laid (...); of M with their walls whole V"
scan_all()    { grep -a 'where a stair lands' "$1" | sed 's/.*where a stair lands: of *\([0-9]*\) stairs.*/\1/'; }
scan_before() { grep -a 'where a stair lands' "$1" | sed 's/.*where a stair lands: of *[0-9]* stairs *\([0-9]*\) stand.*/\1/'; }
scan_after()  { grep -a 'where a stair lands' "$1" | sed 's/.*with their walls whole *\([0-9]*\).*/\1/'; }
scan_left()   { grep -a '^square scan, walls:' "$1" | sed 's/.*; *\([0-9]*\) blocks left after building.*/\1/'; }
if grep -aq '^exit ' "$TMP/scan_on.log" || grep -aq '^exit ' "$TMP/scan_off.log"; then
  fail "the squares founded alone: a scan did not end well ($(grep -a '^exit ' "$TMP"/scan_o*.log | head -n 1))"
else
  n=$(scan_all "$TMP/scan_on.log"); ub=$(scan_before "$TMP/scan_on.log"); ua=$(scan_after "$TMP/scan_on.log")
  uo=$(scan_after "$TMP/scan_off.log"); left=$(scan_left "$TMP/scan_on.log")
  if [ -z "$n" ] || [ -z "$ua" ] || [ -z "$uo" ]; then
    fail "the squares founded alone: no count of their stairs"
  else
    [ "$n" -ge 10 ] || fail "the squares founded alone: $n stairs, fewer than ten"
    [ "$ub" -ge 1 ] || fail "the squares founded alone: no stair stands against a path that is not at one row as it is laid (nothing for the rule to do)"
    [ "$ua" -eq 0 ] || fail "the squares founded alone: $ua of $n stairs uneven with their walls whole"
    [ "$uo" -ge 1 ] || fail "the squares founded alone, --no-stair-landing: none uneven with their walls whole"
    [ "$left" = 0 ] || fail "the squares founded alone: $left blocks of their walls left after building"
    echo "squares founded alone by 800 900: of $n stairs $ub stand against a path that is not at one row as it is laid, none once their walls are whole (nothing of their walls left); with --no-stair-landing $uo"
  fi
fi

rm -rf "$TMP"
[ $FAIL = 0 ] && echo "a stair's landing: all passed"
exit $FAIL
