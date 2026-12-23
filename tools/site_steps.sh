#!/bin/bash
# A hovel's walls are stepped (Castle.Colony.Set_Site_Steps, --no-site-steps, and Set_Site_Inward,
# --no-site-inward; the rule set of 2026-12-12, rule 3: docs/conventions/zones_meeting.md).  John, 2026-12-12:
# "the retaining wall is stepped like the sqaure, it is the rule for ALL retaining walls".
#
# A house's site walls itself on its own rim: a block column of stone from its floor to the top of the land
# beside it, however high.  With the first rule a wall of more than a lift (a metre) takes a second block
# column: against the housing zone's own land the rim is the first lift and the land's column beside it
# holds the rest; between two hovels' sites more than a lift apart the first lift stands on the lower site's
# rim and the rest is the higher site's rim.  With the second, where the column beyond the rim is not the
# wall's to take (a path; the third lift between two hovels), the further lifts stand inward, on the site's
# own yard.  Left, and said here without being held: a wall at a path where the yard is one block column
# deep, and what a wall on the zone's land wants over two lifts.
#
# Counted by `colony_run --sheer-stats`: at every housing zone the block columns topped with laid stone that
# stand more than a lift over one squarely beside them, and what lies beyond them (the zone's own land,
# another hovel's site, a path); and every hovel's ground against its plan as that reads at the end.
#
#   1. the game as it is played, 41 days: no block column of its hovels' stone stands sheer for more than
#      a lift (none of 484 when written), every hovel's ground is ready, thirteen live; with
#      --no-site-inward alone the landing crew still fixes the path. Disable both repairs to see two sheer sides. With
#      --no-site-steps forty sides or more against those do (48);
#   2. the same with a second line of housing pulled up the hillside east of the square on its twentieth
#      day (hour 468). Check eleven homes by the old 34-day mark and all thirteen by 41 days.
#      The second street must still fit seven lots. Require no sheer housing stone anywhere,
#      all fourteen approaches level across their width, every hovel's ground ready and as many
#      hovels standing as with neither rule (13), thirteen living.  (A first cut
#      of the first rule left one hovel's ground unready for a fortnight there, a block column in the
#      corner between two hovels dug down by one house's plan and built up again by the other's, 114
#      stones carried; that run's own line had a hovel's ground still to make at the end, which this part
#      does not pass.)
#   3. the game as it is played saved while its hovels' ground is part made (the first of its fifth,
#      seventh and ninth days at which the save's own count has one hovel's ground ready and another's
#      still to make), loaded and run on to its thirteenth: the straight run's state.
#
#   tools/site_steps.sh       (about two minutes, release; exits 1 on a failure)
#   BIN=dir   another build's bin directory
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
export BIN
TMP=$(mktemp -d)
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
HILL="--later 468 housing-pull 1270 1050 1304 1050 2"

( tools/today_run.sh 41 --sheer-stats > "$TMP/today_on.log" 2>&1 || echo "exit $?" >> "$TMP/today_on.log" ) &
( tools/today_run.sh 41 --sheer-stats --no-site-steps > "$TMP/today_off.log" 2>&1 || echo "exit $?" >> "$TMP/today_off.log" ) &
( tools/today_run.sh 41 --sheer-stats --no-site-inward --no-landing-walls > "$TMP/old_rim.log" 2>&1 || echo "exit $?" >> "$TMP/old_rim.log" ) &
( tools/today_run.sh 41 --sheer-stats --no-site-inward > "$TMP/today_rim.log" 2>&1 || echo "exit $?" >> "$TMP/today_rim.log" ) &
( tools/today_run.sh 41 $HILL --sheer-stats --stair-stats --hands-stats > "$TMP/hill_on.log" 2>&1 || echo "exit $?" >> "$TMP/hill_on.log" ) &
( tools/today_run.sh 41 $HILL --sheer-stats --no-site-steps > "$TMP/hill_off.log" 2>&1 || echo "exit $?" >> "$TMP/hill_off.log" ) &
( tools/today_run.sh 41 $HILL --sheer-stats --no-site-inward > "$TMP/hill_rim.log" 2>&1 || echo "exit $?" >> "$TMP/hill_rim.log" ) &
( tools/today_run.sh 13 --sheer-stats > "$TMP/straight.log" 2>&1 || echo "exit $?" >> "$TMP/straight.log" ) &
for at in 5 7 9; do
  ( tools/today_run.sh $at --sheer-stats --save "$TMP/part_$at.castle" > "$TMP/save_$at.log" 2>&1 || echo "exit $?" >> "$TMP/save_$at.log" ) &
done
wait

# Of a run's housing zones: the block columns of stone that stand sheer, those topped with stone; the sides
# of the sheer ones against land (nobody's or the zone's own), another hovel's site, a path, anything else;
# the hovels whose ground is ready and those whose ground is still to make.
#   "stone sheer at the end: zone N, HABITATION_ZONE: S block columns topped ...; K of them stand ..."
#   "  sheer beyond: zone N: ...: a nobody's ground, b its own zone's that is no site, c another zone's,
#      d a path's strip, e a strip kept for a wall, f an earlier house's site, g a later house's"
#   "sites at the end: R hovels with their ground ready, G with it still to make; ..."
tally() {
  awk '
    /^stone sheer at the end: zone +[0-9]+, HABITATION_ZONE/ {
      z = $7; sub(",", "", z); hz[z] = 1
      for (i = 1; i <= NF; i++) {
        if ($i == "of" && $(i+1) == "them" && $(i+2) == "stand") sheer += $(i-1)
        if ($i == "block" && $(i+1) == "columns" && $(i+2) == "topped") stone += $(i-1)
      }
    }
    /^  sheer beyond: zone +[0-9]+:/ {
      z = $4; sub(":", "", z)
      if (z in hz) {
        n = split($0, a, /: */); m = split(a[n], b, /, */)
        for (i = 1; i <= m; i++) {
          split(b[i], c, " "); v = c[1] + 0
          if (i <= 2) land += v; else if (i == 4) path += v; else if (i >= 6) sites += v; else other += v
        }
      }
    }
    /^sites at the end:/ { ready = $5; tomake = $11; seen = 1 }
    END { if (seen && length(hz) > 0) printf "%d %d %d %d %d %d %d %d\n", sheer, stone, land, sites, path, other, ready, tomake }
  ' "$1"
}
living()   { grep -a '^colony:' "$1" | tail -n 1 | sed 's/.* \([0-9]*\) living.*/\1/'; }
standing() { grep -a '^housing:' "$1" | tail -n 1 | sed 's/^housing: *\([0-9]*\) standing.*/\1/'; }
ended()    { ! grep -aq '^exit ' "$1"; }

# The sheer count misses redundant ledges below a lift and exposed
# soil beneath a correctly placed cap. Check the paid courses against
# a new survey of the finished street after the last doorway is cut.
check_banks() {
  local log=$1 street=$2
  grep -Eq '^sites at the end: .* with it still to make; 0 block columns of their sites,' "$log" ||
    fail "$street: the built walls disagree with the final survey ($(grep '^sites at the end:' "$log"))"
  grep -Eq '^landing walls: lifted [1-9][0-9]* blocks,' "$log" ||
    fail "$street: no redundant stone recovered"
}

# The two streets run east from the square along y = 1050. Only
# sample the facing banks, so ordinary wall work at the square
# cannot stand in for a footing. The hands run backwards to lift
# a cap and forwards to lay stone. Compare consecutive seconds
# from one worker on the same block, even with others in between.
check_bank_hands() {
  awk '
    /^hands:/ && $5 == "LAY_STONE" {
      if (NF != 16 || $2 !~ /^[0-9]+$/ || $3 != "s" || $7 != "at" || $11 != "to" || $15 != "STONE") {
        bad = $0
        next
      }
      for (i = 6; i <= 14; i++) {
        if (i != 7 && i != 11 && $i !~ /^-?[0-9]+[.][0-9]+$/) { bad = $0; next }
      }
      if ($12 < 1236 || $12 > 1304 || $13 < 1049 || $13 > 1051 || ($13 > 1049.5 && $13 < 1050.5)) next
      # Allow two centimetres on Bank_Reach (0.32..0.90 m)
      # for the rounded feet and target coordinates.
      d = sqrt(($8 - $12)^2 + ($9 - $13)^2)
      if ($16 != 1 || $6 < 0 || $6 > 1 || d < 0.30 || d > 0.92) bad = $0
      who = $4
      spot = $12 SUBSEP $13 SUBSEP $14
      if (who in second && second[who] + 1 == $2 && target[who] == spot) {
        if ($6 < progress[who]) lift[spot] = 1
        if ($6 > progress[who]) {
          # Stand down in the lane to lay a footing under an existing cap.
          if ($10 - $14 > 0.26 || $10 - $14 < -0.64 || height[who] > 0.26 || height[who] < -0.64) bad = $0
          lay[spot] = 1
        }
      }
      second[who] = $2
      target[who] = spot
      height[who] = $10 - $14
      progress[who] = $6
      if (d > longest) longest = d
    }
    END {
      for (s in lift) if (s in lay) bad = "reversed direction on a single target"
      if (bad || !length(lift) || !length(lay)) {
        print "FAIL: hillside cap lifts, footing placements, invalid sample", length(lift), length(lay), bad
        exit 1
      }
      printf "Hillside cap lifts %d, footing placements %d, farthest reach %.3f m.\n", length(lift), length(lay), longest
    }' "$1"
}

# 1. the game as it is played
if ! ended "$TMP/old_rim.log" || ! ended "$TMP/today_on.log" || ! ended "$TMP/today_off.log" || ! ended "$TMP/today_rim.log"; then
  fail "the game as it is played: a run did not end well ($(grep -a '^exit ' "$TMP/old_rim.log" "$TMP"/today_o*.log "$TMP/today_rim.log" | head -n 1))"
else
  read -r sh st la si pa ot re tm <<< "$(tally "$TMP/today_on.log")"
  read -r shr str lar sir par otr rer tmr <<< "$(tally "$TMP/today_rim.log")"
  read -r sho sto lao sio pao oto reo tmo <<< "$(tally "$TMP/today_off.log")"
  l=$(living "$TMP/today_on.log")
  if [ -z "$sh" ] || [ -z "$shr" ] || [ -z "$sho" ]; then
    fail "the game as it is played: no count of its hovels' stone"
  else
    [ "$sh" -eq 0 ] || fail "the game as it is played: $sh block columns of its hovels' stone stand sheer ($la sides against the zone's land, $si against another hovel's site, $pa against a path)"
    check_banks "$TMP/today_on.log" "the first street"
    [ "$re" -ge 8 ] && [ "$tm" -eq 0 ] || fail "the game as it is played: $re hovels with their ground ready, $tm with it still to make"
    [ $((lar + sir)) -eq 0 ] || fail "the game as it is played, --no-site-inward: $lar sides sheer against the zone's land and $sir against another hovel's site"
    # The later landing can fix the same two tall sides as the
    # inward lift. Keep a control with both rules switched off.
    read -r _ _ _ _ before _ <<< "$(tally "$TMP/old_rim.log")"
    [ "${before:-0}" -ge 1 ] && [ "$par" -eq 0 ] ||
      fail "first street without inward lifts: ${before:-missing} sheer sides against the path before landing repairs, $par with them"
    [ $((lao + sio)) -ge 40 ] || fail "the game as it is played, --no-site-steps: $((lao + sio)) sides sheer against land or another site, fewer than forty (the count sees nothing of what the rule is for)"
    [ "$l" = 13 ] || fail "the game as it is played: $l living"
    echo "the game as it is played, 41 days: of $st block columns of its hovels topped with stone $sh stand sheer for more than a lift; with --no-site-inward $shr of $str ($par sides against a path, $lar against land, $sir against another site); with --no-site-steps $sho of $sto, $lao sides against land and $sio against another site; $re hovels' ground ready; $l living"
  fi
fi

# 2. with a second line up the hillside
if ! ended "$TMP/hill_on.log" || ! ended "$TMP/hill_off.log" || ! ended "$TMP/hill_rim.log"; then
  fail "with a second line of housing up the hillside: a run did not end well ($(grep -a '^exit ' "$TMP"/hill_o*.log "$TMP/hill_rim.log" | head -n 1))"
else
  read -r sh st la si pa ot re tm <<< "$(tally "$TMP/hill_on.log")"
  read -r shr str lar sir par otr rer tmr <<< "$(tally "$TMP/hill_rim.log")"
  read -r sho sto lao sio pao oto reo tmo <<< "$(tally "$TMP/hill_off.log")"
  l=$(living "$TMP/hill_on.log"); n=$(standing "$TMP/hill_on.log"); no=$(standing "$TMP/hill_off.log")
  if [ -z "$sh" ] || [ -z "$shr" ] || [ -z "$sho" ] || [ -z "$n" ] || [ -z "$no" ]; then
    fail "with a second line of housing up the hillside: no count of its hovels"
  else
    [ "$sho" -ge 60 ] || fail "up the hillside, --no-site-steps: $sho block columns sheer, fewer than sixty (the count sees nothing of what the rule is for)"
    [ "$sir" -ge 10 ] || fail "up the hillside, --no-site-inward: $sir sides sheer between two sites, fewer than ten (the count sees nothing of what the second rule is for)"
    [ "$sh" -eq 0 ] && [ "$st" -gt 0 ] || fail "up the hillside: $sh of $st stone columns stand sheer ($pa sides by paths, $si by sites, $la by land)"
    grep -Eq '^later, after 468\.0 h: housing pulled: .*2 rows zoned, room for 7 hovels' "$TMP/hill_on.log" ||
      fail "up the hillside: the order did not add both rows with seven lots"
    grep -Eq '^stairs at the end: 14 ways .*; 0 land on a path that does not lie at one row' "$TMP/hill_on.log" ||
      fail "up the hillside: expected fourteen approaches with level landings"
    check_banks "$TMP/hill_on.log" "up the hillside"
    check_bank_hands "$TMP/hill_on.log" || FAIL=1
    grep -Eq '^landing walls: .* laid [1-9][0-9]* across the lane$' "$TMP/hill_on.log" ||
      fail "up the hillside: no exposed footings faced with stone"
    # Carrying and moving along a scaffold adds work to each house.
    # Keep the early progress check separate from the finished ground survey.
    if ! grep -Eq '^food: day 54 .*; housing: 1[1-3] standing,' "$TMP/hill_on.log"; then
      fail "up the hillside: fewer than eleven houses by the 34-day checkpoint"
    fi
    [ "$n" -eq 13 ] && [ "$re" -eq 13 ] || fail "up the hillside: expected thirteen finished houses and sites, saw $n and $re"
    [ "$tm" -eq 0 ] || fail "up the hillside: $tm hovels with their ground still to make at the end ($re ready)"
    [ "$n" -ge "$no" ] || fail "up the hillside: $n hovels standing, fewer than the $no with neither rule"
    [ "$l" = 13 ] || fail "up the hillside: $l living"
    echo "with a second line of housing up the hillside from its twentieth day, 41 days: of $st block columns topped with stone $sh stand sheer ($la sides against the zone's land, $si against another hovel's site, $pa against a path); with --no-site-inward $shr of $str ($sir sides against another site, $par against a path); with --no-site-steps $sho of $sto ($lao sides against land, $sio against another site); $n hovels standing ($no with neither rule), $tm with its ground still to make; $l living"
  fi
fi

# 3. saved with its hovels' ground part made, loaded, run on
AT=
for at in 5 7 9; do
  if ended "$TMP/save_$at.log" && [ -s "$TMP/part_$at.castle" ]; then
    read -r sh st la si pa ot re tm <<< "$(tally "$TMP/save_$at.log")"
    if [ -n "$re" ] && [ "$re" -ge 1 ] && [ "$tm" -ge 1 ]; then AT=$at; READY=$re; TOMAKE=$tm; break; fi
  fi
done
if [ -z "$AT" ]; then
  fail "the save: at none of its fifth, seventh and ninth days is one hovel's ground ready and another's still to make"
elif ! ended "$TMP/straight.log"; then
  fail "the save: the straight run did not end well"
else
  $BIN/colony_run --seed 1 --load "$TMP/part_$AT.castle" --days $((13 - AT)) --log-hours 24 > "$TMP/on.log" 2>&1 || echo "exit $?" >> "$TMP/on.log"
  a=$(grep -a '^state: ' "$TMP/straight.log"); b=$(grep -a '^state: ' "$TMP/on.log")
  if [ -n "$a" ] && [ "$a" = "$b" ]; then
    echo "saved on its day $AT with $READY hovels' ground ready and $TOMAKE still to make, loaded and run on to its thirteenth: the straight run's state ($(echo "$a" | cut -d' ' -f2))"
  else
    fail "the save of day $AT, loaded, does not run on to the straight run's state: $(grep -a 'load failed\|^state: \|^exit ' "$TMP/on.log" | head -n 1 | cut -c1-120) for $a"
  fi
fi

rm -rf "$TMP"
[ $FAIL = 0 ] && echo "a hovel's walls stepped: all passed"
exit $FAIL
