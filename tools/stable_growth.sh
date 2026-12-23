#!/usr/bin/env bash
# The five-horse household on real wooded ground. A path limits the
# first order to two stalls. The removed path exposes several tree roots.
set -eu
cd "$(dirname "$0")/.."
bin=${BIN:-./bin}
work=$(mktemp -d)
trap 'if [ "$?" = 0 ]; then rm -rf "$work"; else echo "Stable growth logs in $work" >&2; fi' EXIT
site=(stable-box 1206.5 1050 2)
run() {
  local name=$1
  shift
  "$bin/colony_run" --seed 1 --log-hours 6 --box-stats --stable-stats "$@" >"$work/$name.log" 2>&1
}
# Both a pin and a cord pull must advance over consecutive seconds
# with the same worker, footing and target. On the straight shed a
# second worker also steadies the timber while the pin comes out.
withdrawal() {
  awk -v heading="$2" '
    function mm(x) { return sprintf("%.0f", 1000*x) }
    /^withdraw:/ {
      if (NF != 19 || $2 !~ /^[0-9]+$/ || $4 !~ /^[1-9][0-9]*$/ ||
          $6 !~ /^(DRAW_PIN|HAUL_TIMBER|STEADY_TIMBER|LIFT_PANEL|LIFT_THATCH)$/ ||
          $7 !~ /^[01][.][0-9]+$/ || $7 > 1 ||
          $8 != "at" || $12 != "to" || $16 != "brace" || $17 !~ /^[0-9]+$/ ||
          $18 != "step" || $19 !~ /^(TRUE|FALSE)$/) bad = $0
      for (i = 9; i <= 15; i++) if (i != 12 && $i !~ /^-?[0-9]+[.][0-9]+$/) bad = $0
      who = $4
      xyz = $13 FS $14 FS $15
      sample = $2 FS xyz
      if ($6 == "DRAW_PIN") {
        # Coordinates are printed to millimetres. Allow 2 mm on the
        # 0.56..0.92 m reach and 0.60..1.25 m height above the feet.
        d = sqrt((mm($9) - mm($13))^2 + (mm($10) - mm($14))^2)
        h = mm($15) - mm($11)
        if (sample in pin || d < 558 || d > 922 || h < 598 || h > 1252) bad = $0
        pin[sample] = who
      } else if ($6 == "STEADY_TIMBER") steady[sample] = who
      mark = $6 FS $9 FS $10 FS $11 FS xyz
      if (who in last && $2 == last[who] + 1 && mark == spot[who] && $7 > phase[who]) {
        moving[$6] = 1
        if (!first) first = last[who]
      }
      last[who] = $2
      spot[who] = mark
      phase[who] = $7
    }
    END {
      for (s in steady) if (s in pin && steady[s] != pin[s]) shared = 1
      if (bad || !first || !moving["DRAW_PIN"] || !moving["HAUL_TIMBER"] || (heading == "straight" && !shared)) {
        print "Invalid stable withdrawal in", FILENAME, "pin", moving["DRAW_PIN"]+0,
              "haul", moving["HAUL_TIMBER"]+0, "shared", shared+0, bad > "/dev/stderr"
        exit 1
      }
      print first
    }
  ' "$1"
}
run short --day 20 --time 7 --households --square 1222 1050 0 \
  --later 23 path 1198.5 1044 1198.5 1056 --later 24 "${site[@]}" \
  --days 3.125 --save "$work/short.castle"
grep -q 'stable put down: 2000 block columns of ground' "$work/short.log"
grep -q '^the stable: its building and its pen stand .*fence on 94 of 94' "$work/short.log"

# Give the crew a quarter hour between orders. At three minutes
# both tasks finish but nobody steadies the post for the pin puller.
extend=(--load "$work/short.castle" --later 0 remove-path 1198.5 1050 --later 0.25 "${site[@]}")
run extended "${extend[@]}" --days 2.583333333333 --duty-stats --timber-stats --save "$work/extended.castle"
grep -q 'path removed: 12 m' "$work/extended.log"
grep -q 'stable put down: 1440 block columns of ground' "$work/extended.log"
grep -Eq 'box after that order: [1-9][0-9]* trees or stumps still' "$work/extended.log"
grep -q '^colony: 27 in the band, 27 living,' "$work/extended.log"
grep -q "^the stable's box at the end: .* 0 of them with no way to the stake" "$work/extended.log"
last=$(grep '^the stable: ' "$work/extended.log" | tail -n 1)
echo "$last" | grep -q 'its building and its pen stand .*fence on 130 of 130.*5 horses in it (5 in its stalls), 3 carts'
# The same run covers the two original beds, then all five after
# expansion. Count distinct floor positions, not animation samples.
cleaned_bays() {
  awk '/^stall work at .* mucking / {bed[$(NF-1),$NF]=1} END {print length(bed)+0}' "$1"
}
[[ $(cleaned_bays "$work/short.log") -eq 2 ]]
[[ $(cleaned_bays "$work/extended.log") -eq 5 ]]
awk '/^duty: .*PICKING mucking out a stall/ {
       if ($7 != "SHOVEL" || $9 != "SHOVEL") exit 1
       seen=1
     } END {if (!seen) exit 1}' "$work/extended.log"
# At the handover, the old cross fence is still up inside the new one.
# Save on the first worker's actual stroke and finish from that instant.
first=$(awk '/^duty: .*holding BUILDERS_ROLL .*taking out the stable/ {print $2; exit}' "$work/extended.log")
tick=$(withdrawal "$work/extended.log" straight)
[[ $first -gt 0 && $tick -ge $first && $tick -lt 3720 ]]
# The stable runs west from x=1212.5. Its new nine metres include the
# trees where loose stacks used to remain underneath the builders.
awk '
    /^request:/ && $2 == 0 {first = $31}
    /^request:/ {last = $31}
    /^duty: .*holding BUILDERS_ROLL .*PICKING building the stable/ {framing = 1}
    /^logs:/ && $8 >= 1191 && $8 < 1200 && $9 >= 1045 && $9 < 1055 && (framing || $18 == "FOOTPATH") {
        print "Timber left on stable ground", $0
        bad = 1
        exit 1
    }
    END {if (bad || !framing || last <= first) exit 1}
' "$work/extended.log"
days() { awk -v s="$1" 'BEGIN {printf "%.15f",s/1440}'; }
run strike "${extend[@]}" --days "$(days "$tick")" --save "$work/strike.castle"
grep -Eq '^the stable: new enclosure standing, [1-9][0-9]* blocks .* 2 stalls open.*fence on 130 of 130' "$work/strike.log"
# Keep the new bays closed while their bedding is being laid. Replay
# from a worker spreading the second sheaf with the first bed finished.
spreading='^duty: .*holding EMPTY .*PICKING spreading straw in a stall'
[[ $(grep -c "$spreading" "$work/extended.log") -eq 3 ]]
bed=$(awk -v pattern="$spreading" '$0 ~ pattern && ++n == 2 {print $2; exit}' "$work/extended.log")
[[ $bed -gt $tick && $bed -lt 3719 ]]
run bedding --load "$work/strike.castle" --days "$(days "$((bed + 1 - tick))")" --duty-stats --save "$work/bedding.castle"
# Every worker on the old end must resume on the same piece, including
# the paused frame at second zero. Only the clock origin has changed.
awk -v start="$tick" -v end="$((bed + 1))" '/^withdraw:/ && $2 >= start && $2 <= end {
    $2 -= start; print
}' "$work/extended.log" >"$work/from-strike"
grep '^withdraw:' "$work/bedding.log" >"$work/resumed"
cmp "$work/from-strike" "$work/resumed"
grep -q '^the stable: bedding stalls, 2 left, 2 stalls open' "$work/bedding.log"
grep -q '^household: .*PICKING spreading straw in a stall' "$work/bedding.log"
run finish --load "$work/bedding.castle" --days "$(days "$((3719 - bed))")" --save "$work/finish.castle"
cmp "$work/extended.castle" "$work/finish.castle"
echo 'Two stalls stayed open through enclosure and three fresh beds. Both reloads reproduced all five horses and three carts.'

# Keep the same walking map from the first two stalls to all five.
# The far side of this diagonal paddock rises 1.5 m above the shed.
# A hand looking for shed-level ground stopped at 89 of 213 posts.
# Reopen at 08:30. With the loaded walk after turnout this gives the
# hand on the line three full samples on the former upper rail below.
run hillside --day 20 --time 7 --households --square 1222 1050 1 \
  --later 23 path 1200 1062 1211 1073 --later 24 stable-box 1211 1061 1 \
  --later 73.5 remove-path 1205 1067 --later 73.55 stable-box 1211 1061 1 \
  --days 5.70833333333333 --duty-stats --dressing-stats --save "$work/hillside.castle"
# The five horses leave a tight passage on this heading. Both occupied
# beds must actually reach the rail before any new stalls open.
awk '/^dressing stock:/ && $6 < 4500 && $8 == 2 && $10 == 0 && $18 == 0 && $20 == 0 {done=1}
     END {exit !done}' "$work/hillside.log"
withdrawal "$work/hillside.log" diagonal >/dev/null
awk '/^dressing stock:/ && $8 == 5 && $10 == 6 && $18 == 0 && $20 == 0 {done=1}
     END {exit !done}' "$work/hillside.log"
# The growing shed takes two former uprights through its turn.
# On this save the joint between them used to hang in empty air.
# Require consecutive contact on this exact span whether a worker
# reaches the pin by hand or works the joint with a line.
awk '/^rail contact:/ && $8 == 1065.271 && $9 == 17.375 && $12 == $8 && $13 == $9 &&
     (($7 == 1203.899 && $11 == 1202.131) || ($7 == 1202.131 && $11 == 1203.899)) {
        if ($5 in last && $3 == last[$5] + 1) advanced=1
        last[$5]=$3
     }
     END {if (!advanced) exit 1}' "$work/hillside.log"
grep -q 'stable put down: 2059 block columns of ground' "$work/hillside.log"
grep -q 'stable put down: 3675 block columns of ground' "$work/hillside.log"
# A diagonal cart used to leave a pocket between its bed and the
# fence. Check every standing place again with freshly read cart beds.
run yard --load "$work/hillside.castle" --days 0
for sample in hillside yard; do
  grep -Eq "^the stable's box at the end: [1-9][0-9]* block columns a serf could stand on, 0 of them with no way to the stake" "$work/$sample.log"
done
cmp <(grep "^the stable's box at the end:" "$work/hillside.log") <(grep "^the stable's box at the end:" "$work/yard.log")
last=$(grep '^the stable: ' "$work/hillside.log" | tail -n 1)
echo "$last" | grep -q 'its building and its pen stand .*fence on 213 of 213.*bank enclosing 45 of 45.*5 horses in it (5 in its stalls), 3 carts'
grep -q '^the stable beside a path at 45 degrees: .*serf-seconds 0, horse-seconds 0; .*in 1 piece(s) side to side' "$work/hillside.log"
echo 'The diagonal extension followed the hillside and admitted all five horses in one continuous run.'
