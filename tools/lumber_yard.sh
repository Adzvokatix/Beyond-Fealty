#!/bin/bash
# A stockpile designated a lumber yard, and its campfire (the overhaul's second step, 2026-12-10: his "So the
# stockpiles will be built next to a forest. The player can designate as a lumber yard, where the serfs will
# build a little campfire there"; Castle.Colony.Designate_Stockpile, Set_Pile_Purpose, --no-pile-purpose;
# Castle.Colony.Yard_Fire, Set_Yard_Fire, --no-yard-fire; docs/conventions/stores.md, the entries of
# 2026-12-10).
#
# The tests' colony (thirteen with jobs) and the game as it is played:
# 1. on the meadow at 1010 890: a stockpile in the open is refused ("it is not next to a forest", with its
#    count of trees under twelve) and one by the wood to the north-east designated (twelve or more); with
#    --no-pile-purpose that one is refused too ("stockpiles are not designated").
# 2. at the square of the played game (1222 1050): the stockpile west of it designated at the founding;
#    the stockyard refused; that stockpile made one like any other again, ordered removed, and then
#    refused ("this stockpile is to go").  (Until the evening of 2026-12-11 this stockpile stood north of
#    the square, where the land rises three and a half metres across it: a stockpile to be made one level
#    is refused there since, Set_Pile_Fall on his word of that day.  West of it, at 1203 1050, the land is
#    level and by the wood the foresters work: of eight places tried its fire was fed there and at three
#    others.)
# 3. the same lumber yard, six days: its campfire has a place in its own ground with the nine places round
#    it closed; it stands within the first day, nothing lies on its places, and it has burnt more than
#    the two logs it was built with (a forester has fed it); thirteen live.  With --no-yard-fire it is a
#    lumber yard with no campfire.
# 4. at 45 degrees (a square at 840 840 turned, a stockpile along its north-west side by the wood): the
#    same, within four days.  (Two until 2026-12-12: its fire is built of logs lying on the yard's own places,
#    and where the band's first logs are stored, there or in the square's corners, is a matter of which is
#    nearer by a step: with the yard a strip further from its path, Set_Pile_Rim, the first log lies on a
#    place of its own a day and a half later, and its fire stands after 76.9 h, 35.2 with --no-pile-rim.)
# 5. two lumber yards at once at the played square: both campfires stand.
# 6. the game as it is played (tools/today_run.sh: its far stockpile is designated a lumber yard an hour
#    after it is put down, on the third morning), 41 days: designated, and its campfire stands.
#    In a second run, pull two plots beside the lumber yard at hour 57 and check both beds in the camp.
# 7. the lumber yard of part 3 saved while its campfire is being built (nine hours in), while it burns
#    (fifteen) and while it dies down (thirty-seven and a half), each run on to the straight run's state.
# 8. a two-bed timber hovel saved during walling, its builder given another job six minutes later.
#    On the diagonal yard's uphill path, walk to both beds without crossing a wall.
# 9. Save a gable on its supports, reload and finish or change builders during the lift.
# 10. Pull the same hillside row from the other end before designating the yard.
# Nothing here measures what the fire or the designation costs the band: only that they happen.
#   tools/lumber_yard.sh       (about a minute, release; exits 1 on a failure)
#   tools/lumber_yard.sh --building-only   (the builders through the last course)
#   tools/camp_choices.sh                  (the two builders and the log trips alone)
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=$(mktemp -d)
FAIL=0
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
MEADOW="--square 1010 890 0 --stockpile-box 1010 909.5 0 --stockpile-box 1042 938 0 --lumber-yard 1010 912 --lumber-yard 1042 940"
NORTH="--square 1222 1050 0 --stockpile-box 1203 1050 2 --lumber-yard 1203 1050"       # (west of the square since 2026-12-11: above)
ORDERS="--stockyard-box 1222 1030.5 4 --later 1 lumber-yard 1222 1030 --later 2 no-lumber-yard 1203 1050 --later 3 remove-stockpile 2 --later 4 lumber-yard 1203 1050"
SLOPE="--square 840 840 1 --stockpile-box 831.4 848.6 1"
ASLANT="$SLOPE --lumber-yard 831.4 848.6"
TWO="--square 1222 1050 0 --stockpile-box 1203 1050 2 --stockpile-box 1200 1030 4 --lumber-yard 1203 1050 --lumber-yard 1200 1030"
STATS="--log-hours 24 --yard-stats"

run() { local name=$1; shift; ( "$@" > "$TMP/$name.log" 2>&1 || echo "exit $?" >> "$TMP/$name.log" ) & }
# A complete wooded-edge house, with a second bed under the same roof.
LODGE=(--square 1010 890 0 --stockpile-box 1042 938 0 --lumber-yard 1042 938
       --later 0.1 housing-pull 1034 931.5 1052 931.5 2)
days=14
# The replacement may start after the second night. Allow time for
# the last roof course and dressing while omitting the occupancy run.
if [ "${1:-}" = --building-only ]; then days=9; fi
# Find a real joint instead of assuming the same worker is driving a
# peg at exactly 48 hours. Keep the six-minute delay before reassignment.
run lodge_save "$BIN/colony_run" $BAND "${LODGE[@]}" --days 4 --box-stats --until-wall-joint --save "$TMP/lodge.castle"
saved=$!
run hillside "$BIN/colony_run" $BAND $ASLANT --later 0.1 housing-pull 819 846 833 860 2 \
    --days "$days" --box-stats --turn-stats --level-stats --wright-stats --site-map --save-gable "$TMP/gable.castle"
# Issue both orders before a worker starts the first house.
run reversed "$BIN/colony_run" $BAND $SLOPE --later 0.1 housing-pull 833 860 819 846 2 \
    --later 0.1 lumber-yard 831.4 848.6 --days "$days" --box-stats --turn-stats --level-stats

resume_building() {
  local change remaining
  read -r split_second member builder < <(awk '/^wall joint:/ {print $3, $4, $5; exit}' "$TMP/lodge_save.log") || {
    echo "FAIL: no wall joint recorded in $TMP/lodge_save.log"
    exit 1
  }
  change=$(awk -v s="$split_second" 'BEGIN {printf "%.12f", (s + 6) / 60}')
  remaining=$(awk -v s="$split_second" -v days="$days" 'BEGIN {printf "%.12f", days - s / 1440}')
  run lodge "$BIN/colony_run" $BAND "${LODGE[@]}" --later "$change" job "$member" Gatherer \
      --days "$days" --box-stats --wright-stats --site-map
  run lodge_loaded "$BIN/colony_run" --seed 1 --load "$TMP/lodge.castle" --later 0.1 job "$member" Gatherer \
      --days "$remaining" --box-stats --wright-stats
}

# With --no-frame-steps crews reached 20 of 144 timbers on the level
# and 12 of 134 on the slope. Check both strokes and allow changes to
# the order of work and the number of pieces that share a bout.
check_contacts() {
  awk '
    /^timber contacts:/ { total=$3 }
    /^braced at the frame:/ { posts=$6+0; joints=$8+0; bay=$11+0 }
    /^wright impacts:/ { timber=$4+$6 }
    END {
      if (!posts || !joints || !bay || !timber || posts+joints != total || 5*total < timber) {
        print "FAIL: braced", posts+0, "posts and", joints+0, "joints in", timber, "timber strokes,", bay+0, "on bay"
        exit 1
      }
    }
  ' "$1"
}

# Replay one minute to find the rope pull. Reassign the builder
# during that pull. This must free the same bundle and release
# the old builder's roll. A second loan is allowed while the first
# worker is still walking back to the square.
check_gable() {
  local s id who expected change
  read -r s id who < <(awk '/^gable save:/ {print $3,$4,$5; exit}' "$TMP/hillside.log") || return 1
  expected=$(sed -n 's/^after gable: //p' "$TMP/hillside.log")
  [[ -n $expected && -s "$TMP/gable.castle" ]] || return 1
  local args=("$BIN/colony_run" --seed 1 --load "$TMP/gable.castle" --wright-stats)
  "${args[@]}" --days 0.041666666667 >"$TMP/seated.log" 2>&1 || return 1
  change=$(awk -v who="$who" '/^on rope:/ && $3==who && $10=="at" {printf "%.12f", ($11+1)/60; exit}' "$TMP/seated.log")
  [[ -n $change ]] || return 1
  # The replacement may finish the previous job and collect a
  # builder's roll only after the old three-minute cutoff.
  "${args[@]}" --days 0.25 --duty-stats --hands-stats --tool-stats --site-map \
    --later "$change" job "$id" Gatherer >"$TMP/replace.log" 2>&1 || return 1
  [[ $(sed -n 's/^state: //p' "$TMP/seated.log") = "$expected" ]] &&
    grep -q "^wright: 0 s $who RAISE_GABLE " "$TMP/seated.log" &&
    grep -q "^seated: $who " "$TMP/seated.log" &&
    grep -q "^holding: .* $who RETURNED BUILDERS_ROLL" "$TMP/replace.log" || return 1
  # Fast approaches can finish the other end of the house within
  # these six minutes. Match each charge to its own lift.
  awk -v who="$who" '
    # A released frame may put a whole log back on the stack.
    # Count the displayed logs and boards as boards
    # (six boards per log, up to sixteen blocks per board).
    function boards(   n,i) {
      if (!$29) return 0
      if ($29!="back") bad++
      for (i=30; i<=NF; i+=2) {
        if ($(i+1) ~ /^logs?,?$/) n+=6*$i
        else if ($(i+1) ~ /^boards?$/) n+=$i
        else bad++
      }
      return n
    }
    /^site use:/ && $5==1 && !seats {
      if (!held && $28) {
        held=$28; timber=$14; shown=boards()
      }
      if (held && $14==timber) {
        now=boards()
        # Outside a lift one board stays ready for ordinary work.
        if (now!=int(($14-($28 ? $28 : 16)+15)/16)) bad++
        if (!$28 && now>shown) free=1
        if (free && $28==held && now==shown) reclaimed=1
      }
    }
    /^on rope:/ {
      if (!blocks) {
        if ($3 != who || $7 <= 0) bad++
        before=$5; blocks=$7
      } else if (!seats) {
        if ($3 == who || $5 != before || $7 != blocks) bad++
        replacement=$3
      } else if ($5 < last || $7 <= 0 || active) bad++
      worker=$3; start=$5; cost=$7; active=1
    }
    /^seated:/ {
      if (!active || $2 != worker || $4 != start + cost || $6 != cost) bad++
      if (!seats && $2 != replacement) bad++
      seats++; last=$4; active=0
    }
    /^wright impacts:/ && /unmatched 0, early 0$/ {checked=1}
    END {
      if (!checked || bad || !replacement || seats < 1 || seats > 2 || held!=blocks || !reclaimed) exit 1
      print who " handed the gable over to " replacement ", " blocks " timber blocks charged once."
    }
  ' "$TMP/replace.log"
}

check_building() {
  local log before after
  for log in lodge hillside; do
    grep -Eq '^spare blocks on the floor: peak wood [1-9][0-9]*, straw [1-9][0-9]*, overdrawn 0$' "$TMP/$log.log" &&
      check_contacts "$TMP/$log.log" &&
      awk -v camp=1 -f tools/site_use.awk "$TMP/$log.log" &&
      grep -q '^gables raised: 2$' "$TMP/$log.log" &&
      grep -Eq '^wright impacts: posts [1-9][0-9]*, joints [1-9][0-9]*, thatch [1-9][0-9]*, dressing [1-9][0-9]*, unmatched 0, early 0$' "$TMP/$log.log" &&
      grep -q '^lumber camp hovel at the end: STANDING' "$TMP/$log.log" || return 1
    grep -E '^wright impacts:|^braced at the frame:|^timber contacts:|^spare blocks on the floor:' "$TMP/$log.log"
  done
  before=$(sed -n "s/^wright: $split_second s \\($builder .*\\)/\\1/p" "$TMP/lodge_save.log")
  after=$(sed -n "s/^wright: 0 s \\($builder .*\\)/\\1/p" "$TMP/lodge_loaded.log")
  grep -q "^later, .*$builder is now gatherer" "$TMP/lodge_loaded.log" || return 1
  [[ "$before" == *" FIT_JOINT 0."* && "$before" = "$after" ]] || return 1
  grep -q '^state:' "$TMP/lodge.log" &&
    diff -u <(grep '^state:' "$TMP/lodge.log") <(grep '^state:' "$TMP/lodge_loaded.log") || return 1
  # Check both the operations and which ones could reach a fixed timber.
  awk '/^timber contacts:/ { touches += (++reports == 1 ? 1 : -1) * $3 }
       /^braced at the frame:/ {
         for (i = 6; i <= 8; i += 2) braced[i] += (reports == 1 ? 1 : -1) * $i
         braced[11] += (reports == 1 ? 1 : -1) * $11
       }
       /^wright impacts:/ {
         n++
         for (i = 4; i <= 10; i += 2) count[i] += (n == 1 ? 1 : -1) * $i
         if ($12 + 0 || $14 + 0) bad = 1
       }
       END {
         for (i in count) if (count[i]) bad = 1
         for (i in braced) if (braced[i]) bad = 1
         exit (bad || n != 3 || reports != 3 || touches != 0)
       }' "$TMP/lodge.log" "$TMP/lodge_save.log" "$TMP/lodge_loaded.log" || return 1
  echo "$builder's joint resumes at $split_second s and the replacement finishes with the same counts and state."
  # These runs use different settlements and save files.
  BIN="$BIN" tools/camp_choices.sh > "$TMP/choices.log" 2>&1 &
  local choices=$! gable=0
  check_gable || gable=1
  wait "$choices" || { cat "$TMP/choices.log"; return 1; }
  cat "$TMP/choices.log"
  if (( gable )); then echo "FAIL: gable lift or replacement at the hillside camp"; return 1; fi
  local report='^(state:|camp bay at the end:|lumber camp hovel at the end:|  level: hovel 1 |  house 1 )'
  grep -q '^state:' "$TMP/hillside.log" &&
    diff -u <(grep -E "$report" "$TMP/hillside.log") <(grep -E "$report" "$TMP/reversed.log") || return 1
  echo "The reversed housing pull followed by designation gives the same terrace, house, routes and state."
}

wait "$saved"
resume_building
if [ "${1:-}" = --building-only ]; then
  wait
  check_building || { echo "FAIL: builder logs in $TMP"; exit 1; }
  rm -r "$TMP"
  exit 0
fi

run meadow     $BIN/colony_run $BAND $MEADOW --days 0.0625 $STATS
run meadow_off $BIN/colony_run $BAND $MEADOW --no-pile-purpose --days 0.0625 $STATS
run orders     $BIN/colony_run $BAND $NORTH $ORDERS --days 0.25 $STATS
run north      $BIN/colony_run $BAND $NORTH --days 6 $STATS
run north_off  $BIN/colony_run $BAND $NORTH --no-yard-fire --days 2 $STATS
run aslant     $BIN/colony_run $BAND $ASLANT --days 4 $STATS
run two        $BIN/colony_run $BAND $TWO --days 2 $STATS
run today      env BIN=$BIN tools/today_run.sh 41 --yard-stats --crock-stats
# Builders now carry and erect their scaffold. On day 44 (24 days in) seven houses stand
# and the camp is still receiving materials. The last of the ten houses stands by day 50.
run wooded_home env BIN=$BIN tools/today_run.sh 32 --later 57 housing-pull 1134 1022 1134 1052 2 \
    --yard-stats --watch 8 36690 36781
for at in 0.375 0.625 1.5625; do
  run "save_$at" $BIN/colony_run $BAND $NORTH --days $at $STATS --save "$TMP/at_$at.castle"
done
run straight   $BIN/colony_run $BAND $NORTH --days 2 $STATS
wait
for at in 0.375 0.625 1.5625; do
  rest=$(echo "2 - $at" | bc)
  run "on_$at" $BIN/colony_run --seed 1 --load "$TMP/at_$at.castle" --days $rest $STATS
done
wait

broken() { grep -c '^exit \|raised \|load failed' "$1"; }
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
said() { grep -c "$2" "$1"; }
end_yard() {  # LOG ZONE: the yard's line at the end
  grep "^yard at the end: zone $2," "$1" | tail -n 1
}
num() {  # LINE PATTERN: the number before PATTERN
  echo "$1" | sed -n -E "s/.*[^0-9]([0-9]+)$2.*/\1/p"
}

# ---- 1. where a forest is
open_line=$(grep '^lumber yard' "$TMP/meadow.log" | sed -n 1p)
wood_line=$(grep '^lumber yard' "$TMP/meadow.log" | sed -n 2p)
off_line=$(grep '^lumber yard' "$TMP/meadow_off.log" | sed -n 2p)
open_n=$(echo "$open_line" | sed -n -E 's/.*not next to a forest: ([0-9]+) trees? stands? within.*/\1/p')
wood_n=$(echo "$wood_line" | sed -n -E 's/^lumber yard designated: stockpile [0-9]+, ([0-9]+) trees standing.*/\1/p')
if [ "$(broken "$TMP/meadow.log")" = 0 ] && [ -n "$open_n" ] && [ "$open_n" -lt 12 ] && [ -n "$wood_n" ] && [ "$wood_n" -ge 12 ] \
   && echo "$off_line" | grep -q 'lumber yard refused: stockpiles are not designated'; then
  echo "on the meadow: a stockpile in the open refused ($open_n trees within 30 m), one by the wood designated ($wood_n); with --no-pile-purpose: refused, \"stockpiles are not designated\""
else
  echo "FAIL: on the meadow: in the open '${open_line}' (refused, under 12 trees); by the wood '${wood_line}' (designated, 12 or more); with --no-pile-purpose '${off_line}' (refused); $(broken "$TMP/meadow.log") runs broken"
  FAIL=1
fi

# ---- 2. what is never designated
if [ "$(broken "$TMP/orders.log")" = 0 ] && [ "$(said "$TMP/orders.log" '^lumber yard designated: stockpile 2,')" = 1 ] \
   && [ "$(said "$TMP/orders.log" 'lumber yard refused: the stockyard is the colony.s own store')" = 1 ] \
   && [ "$(said "$TMP/orders.log" 'stockpile 2 is a lumber yard no more')" = 1 ] \
   && [ "$(said "$TMP/orders.log" 'lumber yard refused: this stockpile is to go')" = 1 ]; then
  echo "at the played square: a stockpile designated at the founding; the stockyard refused; made one like any other again, ordered removed, and refused"
else
  echo "FAIL: at the played square: designated $(said "$TMP/orders.log" '^lumber yard designated') times (1), the stockyard refused $(said "$TMP/orders.log" 'the stockyard is the colony.s own store') (1), made a stockpile again $(said "$TMP/orders.log" 'is a lumber yard no more') (1), refused when to go $(said "$TMP/orders.log" 'this stockpile is to go') (1); $(broken "$TMP/orders.log") runs broken"
  FAIL=1
fi

# ---- 3. its campfire
fire_check() {  # LOG ZONE WITHIN_H LABEL [N: which campfire to stand in the run, 1 the first]
  local log=$1 z=$2 within=$3 label=$4 nth=${5:-1} line at burnt clear shut laden
  line=$(end_yard "$log" "$z")
  at=$(grep "a lumber yard's campfire stands" "$log" | sed -n "${nth}p" | sed -n -E 's/^after ([0-9.]+) h:.*/\1/p')
  burnt=$(num "$line" ' logs burnt')
  clear=$(num "$line" ' places kept clear for it')
  shut=$(echo "$line" | sed -n -E 's/.*places kept clear for it \( *([0-9]+) of them closed\).*/\1/p')
  laden=$(num "$line" ' with something on them')
  if [ "$(broken "$log")" = 0 ] && [ -n "$at" ] && [ "$(echo "$at <= $within" | bc)" = 1 ] && [ "$clear" = 9 ] && [ "$shut" = 9 ] \
     && [ "$laden" = 0 ] && echo "$line" | grep -q ', a lumber yard;' && [ "$(living "$log")" = "13 living" ]; then
    echo "$label: its campfire stands after $at h, the nine places round it closed and clear, $burnt logs burnt by the end; 13 living"
    BURNT=$burnt
  else
    echo "FAIL: $label: its campfire stands after ${at:-never} h (within $within), ${clear:-?} places kept clear for it (9), ${shut:-?} of them closed (9), ${laden:-?} with something on them (0); $(living "$log"); $(broken "$log") runs broken: '$line'"
    FAIL=1
    BURNT=0
  fi
}
fire_check "$TMP/north.log" 2 24 "at the played square, 6 days"
if [ "${BURNT:-0}" -lt 3 ]; then
  echo "FAIL: at the played square, 6 days: $BURNT logs burnt (more than the two it was built with: a forester feeds it of a morning)"
  FAIL=1
fi
off_line=$(end_yard "$TMP/north_off.log" 2)
if echo "$off_line" | grep -q ', a lumber yard;.*no campfire$' && [ "$(broken "$TMP/north_off.log")" = 0 ]; then
  echo "with --no-yard-fire: a lumber yard with no campfire"
else
  echo "FAIL: with --no-yard-fire: '$off_line' (a lumber yard, no campfire)"
  FAIL=1
fi

# ---- 4. at 45 degrees, 5. two at once
fire_check "$TMP/aslant.log" 2 96 "at 45 degrees, 4 days"
fire_check "$TMP/two.log" 2 24 "two at once, the first"
fire_check "$TMP/two.log" 3 24 "two at once, the second" 2
if [ "$(grep -c "a lumber yard's campfire stands" "$TMP/two.log")" != 2 ]; then
  echo "FAIL: two at once: $(grep -c "a lumber yard's campfire stands" "$TMP/two.log") campfires stood (2)"
  FAIL=1
fi

# ---- 6. the game as it is played
d_line=$(grep 'lumber yard designated' "$TMP/today.log" | head -n 1)
fire_check "$TMP/today.log" "$(echo "$d_line" | sed -n -E 's/.*stockpile ([0-9]+),.*/\1/p')" 72 "the game as it is played, 41 days"
if [ -z "$d_line" ]; then
  echo "FAIL: the game as it is played: its far stockpile was not designated"
  FAIL=1
fi

# With the second cart and the fence beside both rails, reach the
# open tail on the cart's level. Follow the same ration through the
# return to the horse and the walk from the cart to the campfire.
# Positions in the one-second trace are rounded to millimetres.
if ! awk '
  /^crock:/ {
    k=$5
    if ($6=="BRING_CROCK") {
      x=$14-$18; y=$15-$19; z=$16-$20
      along=x*cos($21)+y*sin($21); across=y*cos($21)-x*sin($21)
      if (along < -1.34 && across^2 <= 0.151^2 && z^2 <= 0.251^2 &&
          (along+0.48)^2 + across^2 <= 1.025^2) {
        if ($8!=0 || $10<=0 || $28!="FALSE") bad=1
        carried[k]=$10
      }
    } else if (carried[k]) {
      if ($6=="SERVE_CAMP") {
        if (!aboard[k] || $8!=0 || $10!=carried[k]) bad=1
        served++; carried[k]=0; aboard[k]=0
      } else {
        if ($8!=carried[k] || $10!=0) bad=1
        if ($6=="BACK_TO_TEAM") aboard[k]=1
      }
    }
  }
  END {
    for (k in carried) if (carried[k]) bad=1
    if (bad || !served) exit 1
    print served, "tail transfers observed from the open cart to the fire."
  }
' "$TMP/today.log"; then
  echo "FAIL: no reachable tail transfer or a ration changed on its way to camp"
  FAIL=1
fi

# Food deposited by a real collection trip and eaten at the far yard.
if ! awk '/^camp meals at the end:/ { if ($8 + 0 > $12 + 0 && $8 + 0 > 0) served=1 } END { exit !served }' "$TMP/today.log"; then
  echo "FAIL: no cart-borne stew was eaten at the standard lumber camp"
  FAIL=1
else
  grep '^camp meals at the end:' "$TMP/today.log"
fi
if ! check_building; then
  echo "FAIL: builder logs in $TMP"
  FAIL=1
fi
house=$(grep '^lumber camp hovel at the end: STANDING' "$TMP/lodge.log")
if awk '$8 == "residents" && $9 + 0 > 0 && $10 + 0 > 0 && $9 + 0 != $10 + 0 && $12 == 1 && $13 == 1 { housed=1 }
        END { exit !housed }' <<< "$house" &&
   grep -q '^lumber camp hovel at the end: WALLING' "$TMP/lodge_save.log" &&
   grep -q "^housing: .*built by $builder" "$TMP/lodge_save.log" &&
   grep -Eq '^camp bay at the end: (LEFT|RIGHT)_BAY, courses ([1-9]|1[0-7]),' "$TMP/lodge_save.log" &&
   grep -Eq '^camp bay at the end: (LEFT|RIGHT)_BAY, courses (18|20),' "$TMP/lodge.log" &&
   [ "$(grep '^camp bay at the end:' "$TMP/lodge.log")" = "$(grep '^camp bay at the end:' "$TMP/lodge_loaded.log")" ] &&
   [ -n "$(grep '^state:' "$TMP/lodge.log")" ] &&
   [ "$(grep '^state:' "$TMP/lodge.log")" = "$(grep '^state:' "$TMP/lodge_loaded.log")" ]; then
  echo "$house; reassigning the builder during walling reaches the same day-fourteen state"
else
  echo "FAIL: expected two residents in separate beds and matching replay: $house"
  FAIL=1
fi

if grep -Eq '^camp bay at the end: (LEFT|RIGHT)_BAY, courses (18|20), turn -0\.79, .*fitted terrace$' "$TMP/hillside.log" &&
   grep -Eq '^  level: hovel 1 .*\(4 of 4 laid\).*as made: .* of 12[0-9][0-9] columns, .* 4 stones in its ground' "$TMP/hillside.log" &&
   grep -Eq '^lumber camp hovel at the end: STANDING, residents [1-9][0-9]* [1-9][0-9]*, beds 1 1$' "$TMP/hillside.log" &&
   grep -q "^  house 1 (STANDING.* 0 not at its pad's level.*in a wall as drawn 0;" "$TMP/hillside.log" &&
   grep -q "a way from the stake to its bed: FOUND, 0 points of it in a wall; to its second bed: FOUND, 0 points of it in a wall" "$TMP/hillside.log"; then
  echo "two beds on the diagonal hillside, with a level pad and clear routes to both"
else
  echo "FAIL: expected a finished, occupied and accessible timber bay on the diagonal hillside"
  FAIL=1
fi

# Follow the handler across the change of route. On seed 1 he backed
# into the shafts on the ground but stepped onto a bough at 36,734 s
# as the team moved off. The berth and first metres out are level.
if ! awk '
  /^watch:/ {
    if (/turning the kit cart about by hand/) turned=1
    if (!turned || home>=3) next
    if ($9 < 16.0 || $9 > 16.5) {
      print "FAIL: handler off the ground", $0
      bad=1
    }
    if (/backing a horse into the shafts/) hitched=1
    if (hitched && /leading a horse with the kit cart to the stable/) home++
  }
  END {exit (bad || home<3)}
' "$TMP/wooded_home.log"; then
  echo "FAIL: missing or ungrounded turn and departure at the lumber camp"
  FAIL=1
else
  echo "The handler turned the cart, hitched the horse and walked out under the branches."
fi

if ! grep -Eq '^food: day 44 .*; housing: ([7-9]|10) standing,' "$TMP/wooded_home.log" ||
   ! grep -q '^housing: 10 standing, 0 being built,' "$TMP/wooded_home.log" ||
   ! grep -Eq '^lumber camp hovel at the end: STANDING, residents [1-9][0-9]* [1-9][0-9]*, beds 1 1$' "$TMP/wooded_home.log" ||
   [ "$(living "$TMP/wooded_home.log")" != "13 living" ] || [ "$(broken "$TMP/wooded_home.log")" != 0 ]; then
  echo "FAIL: expected at least seven houses by day 44 and ten with two residents at the lumber camp by day 52"
  grep -E '^housing:|^lumber camp hovel at the end:' "$TMP/wooded_home.log" | tail -n 2
  FAIL=1
else
  grep '^lumber camp hovel at the end:' "$TMP/wooded_home.log"
fi

# ---- 7. saved while it is built, while it burns, while it dies down
want=$(grep '^state:' "$TMP/straight.log" | awk '{print $2}')
for at in 0.375 0.625 1.5625; do
  got=$(grep '^state:' "$TMP/on_$at.log" | awk '{print $2}')
  how=$(end_yard "$TMP/save_$at.log" 2 | sed -n -E 's/.*its campfire at [0-9. ]+: ([a-z ]+)[,;].*/\1/p')
  if [ -n "$want" ] && [ "$got" = "$want" ]; then
    echo "saved after $at days ($how) and run on to the second day: the straight run's state ($want)"
  else
    echo "FAIL: saved after $at days ($how) and run on to the second day: state ${got:-none}, the straight run's ${want:-none}"
    FAIL=1
  fi
done
exit $FAIL
