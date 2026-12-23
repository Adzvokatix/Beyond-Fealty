#!/bin/bash
# The square holds seed until farms need it. Reuse the same caravan
# for a mid-delivery reload, a change of trade and a new designation.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Farmstead logs kept in $tmp" >&2' ERR
work=(--no-field-work)
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 "${work[@]}" \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        "$@" --pile-map --caravan-stats --duty-stats --log-hours 12 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}
all_stored() {
    awk '$1 == "pile" && $4 == "SEED_GRAIN" {g+=$5}
         $1 == "pile" && $4 == "VEGETABLE_SEED" {v+=$5}
         END {exit !(g==60 && v==20)}' "$tmp/$1.log"
}

site=(--households --square 1222 1050 0)
# Give the workers half a game hour after zoning. With the physical
# rack, ordering at 7.1 let both porters lift in the same second.
late=("${site[@]}" --later 7 stockpile-box 1210 1050 0 --later 7.5 farmstead 1210 1050)
run direct 720 "${late[@]}"
# Save one second after pickup. Work on the square can change who
# takes this job and when the two porters leave.
read -r pickup hand < <(awk '/^duty: .*taking 30 seed grain to the farmstead/ {print $2, $4; exit}' "$tmp/direct.log")
half=$((pickup + 1))
left=$((720 - half))
run half "$half" "${late[@]}"
grep -q "^duty: .* s $hand .*taking 30 seed grain to the farmstead" "$tmp/half.log"
grep -q '^duty: .*fetching vegetable seed for the farmstead' "$tmp/half.log"
if grep -q '^duty: .*taking .* vegetable seed to the farmstead' "$tmp/half.log"; then exit 1; fi
load=(--load "$tmp/half.castle")
run resume "$left" "${load[@]}"
cmp "$tmp/resume.castle" "$tmp/direct.castle"
run trade "$left" "${load[@]}" --later 0.04 job "$hand" Gatherer
for name in resume trade; do
    grep -q '^farmstead: 2 seed grain 30 vegetable seed 20$' "$tmp/$name.log"
    all_stored "$name"
    grep -q '^field: 2 strip 1 .*QUICK_VEGETABLES$' "$tmp/$name.log"
done
# Act on the first tick after loading. The second porter can lift
# the vegetable seed less than a second after the grain is in hand.
run timber "$left" "${load[@]}" --later 0 lumber-yard 1210 1050
grep -q 'lumber yard designated: stockpile 2' "$tmp/timber.log"
grep -q 'GROUND SEED_GRAIN 30 at 1212\.' "$tmp/timber.log"
# The untouched sack stays in its original square slot.
grep -q '^pile .* GROUND VEGETABLE_SEED 20 at 122[89]\.' "$tmp/half.log"
cmp <(grep '^pile .* GROUND VEGETABLE_SEED 20 ' "$tmp/half.log") \
    <(grep '^pile .* GROUND VEGETABLE_SEED 20 ' "$tmp/timber.log")
all_stored timber
if grep -q '^field:' "$tmp/timber.log"; then exit 1; fi

# A food grain order reaches the spring survey. The sowing sacks
# do not fill that order, even after the farm is saved and loaded.
run spring 860 "${late[@]}" --day 5 --reserve grain 10
run spring_again 4 --load "$tmp/spring.castle"
for name in spring spring_again; do
    grep -q '^field: 2 strip 1 .*SPRING_GRAIN$' "$tmp/$name.log"
    all_stored "$name"
done

# With a farm already open, sacks can come straight from the cart.
# A second farm at 45 degrees gets half with no further orders.
run two 860 "${site[@]}" --later 0.1 stockpile-box 1210 1050 0 --later 0.2 farmstead 1210 1050 \
    --later 5 stockpile-box 1234 1063 1 --later 5.1 farmstead 1234 1063
grep -q '^duty: .*taking 20 vegetable seed to the farmstead' "$tmp/two.log"
grep -q '^duty: .*taking 10 vegetable seed to the farmstead' "$tmp/two.log"
grep -q '^pile .*GROUND SEED_GRAIN .* turn 0.785' "$tmp/two.log"
for zone in 2 3; do
    grep -q "^farmstead: $zone seed grain 30 vegetable seed 10$" "$tmp/two.log"
done
all_stored two
for zone in 2 3; do
    grep -q "^field: $zone strip 1 .*QUICK_VEGETABLES$" "$tmp/two.log"
    grep -q "^field: $zone strip 2 .*REST_GRASS$" "$tmp/two.log"
done
# A comparison run with surveying disabled still shares the same sacks.
run stores 2 --load "$tmp/two.castle" --no-farm-strips
if grep -q '^field:' "$tmp/stores.log"; then exit 1; fi
all_stored stores
# Continue from a settled survey, including any wait for more land.
# The same seed cells, pegs and retry clock must survive a second load.
run steady 16 --load "$tmp/two.castle"
run pause 6 --load "$tmp/two.castle"
run again 10 --load "$tmp/pause.castle"
cmp "$tmp/steady.castle" "$tmp/again.castle"
# Put a new stockpile across a surveyed strip. The other farm keeps
# its pegs, a path is laid around the new box and all seed stays real.
read -r x y < <(awk '/^field: 3 strip 1 / { print $6, $7; exit }' "$tmp/two.log")
run over 3 --load "$tmp/two.castle" --later 0.01 stockpile-box "$x" "$y" 0
grep -q 'stockpile put down: 100 places' "$tmp/over.log"
if grep -Fq "field: 3 strip 1 at $x $y " "$tmp/over.log"; then exit 1; fi
cmp <(grep '^field: 2 ' "$tmp/two.log") <(grep '^field: 2 ' "$tmp/over.log")
all_stored over
# Release the hands on the same two farms. Save partway through
# sowing when one section is planted and the next is in the pouch.
work=()
run planted 1060 --load "$tmp/two.castle"
grep -q '^seedbed: 2 strip 1 turned 56 of 56 sown 2 of 2 ROOTS$' "$tmp/planted.log"
grep -q '^seedbed: 3 strip 1 turned 112 of 112 sown 4 of 4 ROOTS$' "$tmp/planted.log"
read -r mid hand < <(awk '
    /^duty: .*sowing vegetable seed on strip 1/ {hand=$4}
    /^sowing: .* s farm 2 strip 1 sown 1 of 2 ROOTS$/ && hand {print $2, hand; exit}
' "$tmp/planted.log")
# Either farm can supply the complete digging, return and sowing
# sequence. The worker who takes the first pouch may be a relief.
awk '
    /^duty: .*holding SHOVEL .*turning the soil on strip 1/ {dig[$4]=1}
    /^duty: .*PUTTING_DOWN returning shovel/ && dig[$4] {returned[$4]=1}
    /^duty: .*holding EMPTY .*fetching vegetable seed for strip 1/ && returned[$4] {pouch[$4]=1}
    /^duty: .*sowing vegetable seed on strip 1/ && pouch[$4] {done=1}
    END {exit !done}
' "$tmp/planted.log"
grep -q "^duty: .* s $hand .*holding EMPTY .*fetching vegetable seed for strip 1" "$tmp/planted.log"
run pouch "$mid" --load "$tmp/two.castle"
grep -q '^seedbed: 2 strip 1 .* sown 1 of 2 ROOTS$' "$tmp/pouch.log"
run finish "$((1060 - mid))" --load "$tmp/pouch.castle"
cmp "$tmp/finish.castle" "$tmp/planted.castle"
run relief 90 --load "$tmp/pouch.castle" --later 0.01 job "$hand" Porter
grep -q '^seedbed: 2 strip 1 .* sown 2 of 2 ROOTS$' "$tmp/relief.log"
awk -v hand="$hand" '/^duty: .*sowing vegetable seed on strip 1/ && $4 != hand {other=1}
                     END {exit !other}' "$tmp/relief.log"
for name in finish relief; do
    awk '$1 == "pile" && $4 == "SEED_GRAIN" {g+=$5}
         $1 == "pile" && $4 == "VEGETABLE_SEED" {v+=$5}
         $1 == "seedbed:" {s+=$10}
         END {exit !(g==60 && v+s==20)}' "$tmp/$name.log"
done
rm -r "$tmp"
echo "Farmstead passed. Seed delivery, sharing, new orders, survey, shovel, sowing, relief and reload."
