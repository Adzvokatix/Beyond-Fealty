#!/bin/bash
# Seed 1, two does. Emma has to take fresh meat before the cured reserve.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
# Reproduce the pre-delivery opening for the two overlapping batches of fresh meat.
tmp=$(mktemp -d)
trap 'echo "Fresh meat logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        "$@" --no-whole-bushes --carcass-stats --duty-stats --log-hours 12 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# Cutting the entire bush changes the hunt. With the old cut both
# batches are on the rail at once so we can check age across a reload.
# Thirty salted and seven fresh from the first doe. Fifteen fresh from the next.
site=(--households --no-rack-delivery --square 1222 1050 0)
run direct 2040 "${site[@]}" --cart-salt 3
pickup=$(awk '/^cuts: .* stored 15 carried 7 / {print $2; exit}' "$tmp/direct.log")
[[ $pickup -gt 0 ]]
held=$((pickup + 2))
run carry "$held" "${site[@]}" --cart-salt 3
first=$(awk '/^cuts: .* stored 7 carried 0 / {print $NF; exit}' "$tmp/carry.log")
[[ $first -gt 0 ]]
grep -q "stored 22 carried 0 aboard 0 oldest tick $first$" "$tmp/carry.log"
grep -q "stored 15 carried 7 aboard 0 oldest tick $first$" "$tmp/carry.log"
grep -q '3 Emma .*taking 7 meat to the pot' "$tmp/carry.log"
grep -q '0 deer salted, 2 not, 68 lb of meat lost' "$tmp/carry.log"

# Save with the old batch in her hands. The final two fresh pounds must
# reach the pot before she dips into the salted reserve.
run rest "$((2040 - held))" --load "$tmp/carry.castle"
grep -q "stored 15 carried 7 aboard 0 oldest tick $first$" "$tmp/rest.log"
second=$(awk '/^cuts: .* stored 15 carried 0 / {print $NF; exit}' "$tmp/rest.log")
[[ $second -gt $first ]]
grep -q "stored 12 carried 3 aboard 0 oldest tick $second$" "$tmp/rest.log"
grep -q "stored 0 carried 2 aboard 0 oldest tick $second$" "$tmp/rest.log"
awk '/^cuts: .* stored 0 carried 0 aboard 0 oldest tick 0$/ {empty=1}
     empty && /3 Emma .*taking [1-9][0-9]* meat to the pot/ {salted=1}
     END {exit !salted}' "$tmp/rest.log"
cmp "$tmp/rest.castle" "$tmp/direct.castle"

# Interrupt the same pickup. The cook returns the meat before the ladle,
# then retrieves exactly that batch on returning to the kitchen.
hours() { awk -v s="$1" 'BEGIN {printf "%.12f",s/60}'; }
run job "$((held + 90))" "${site[@]}" --cart-salt 3 \
    --later "$(hours "$held")" job 3 Gatherer --later "$(hours "$((held + 21))")" job 3 Cook
[[ $(grep -c "stored 22 carried 0 aboard 0 oldest tick $first$" "$tmp/job.log") = 2 ]]
[[ $(grep -c "stored 15 carried 7 aboard 0 oldest tick $first$" "$tmp/job.log") = 2 ]]
grep -q "stored 15 carried 0 aboard 0 oldest tick $second$" "$tmp/job.log"

# With six pounds of salt the entire first doe keeps. Start with the second.
run cured 660 "${site[@]}" --cart-salt 6
grep -q '1 deer salted, 1 not, 45 lb of meat lost' "$tmp/cured.log"
grep -q 'stored 5 carried 10 aboard 0 oldest tick' "$tmp/cured.log"

# A large reserve cannot make fresh cuts keep longer. With no salt,
# the second doe fills the rail. Wait empty-handed until there is room
# for another whole batch, including what the cook is still carrying.
hunt=("${site[@]}" --cart-salt 0 --later 0.1 meat-reserve 140)
run full 480 "${hunt[@]}"
grep -q '^rail: .* fresh 30 lb of 30$' "$tmp/full.log"
grep -q '^carcasses: 2 deer killed' "$tmp/full.log"
grep -q 'Roger want EMPTY holding EMPTY claim EMPTY .*waiting for room on the meat rail' "$tmp/full.log"
run resume 1320 --load "$tmp/full.castle"
awk '/^rail:/ {if ($5 > $8) exit 1; if ($5 < 20) space=1}
     /Roger .*collecting bow and quiver/ && space {bow=1}
     /^game: .*butchered/ && bow {resumed=1}
     END {if (!resumed) exit 1}' "$tmp/resume.log"
run steady 1800 "${hunt[@]}"
cmp "$tmp/steady.castle" "$tmp/resume.castle"

# A second site can share the work. The same lot earmarked for logs
# or ordered removed cannot lend room to the square.
second_site=(--load "$tmp/full.castle" --later 0.1 stockpile-box 1210 1050 0)
run mixed 480 "${second_site[@]}"
# Hunts can return with different size carcasses. Reconcile every
# pound against the two rails, including the original twenty pounds.
awk '/^rail:/ {if ($5 > $8) exit 1; capacity=$8; total=$5}
     /^fresh: zone/ {if ($7 != $9) exit 1; held[$3]+=$7}
     END {if (capacity!=60 || held[1]!=20 || held[2]<=0 || held[2]>30 || total!=held[1]+held[2] || total<=30) exit 1}' "$tmp/mixed.log"
run timber 480 "${second_site[@]}" --later 0.2 lumber-yard 1210 1050
grep -q 'lumber yard designated: stockpile 2' "$tmp/timber.log"
run closed 480 "${second_site[@]}" --later 0.2 remove-stockpile 2
grep -q 'stockpile 2 is to go' "$tmp/closed.log"
for name in timber closed; do
    grep -q '^rail: .* fresh 20 lb of 30$' "$tmp/$name.log"
    grep -q '^carcasses: 2 deer killed' "$tmp/$name.log"
    if grep -Eq '^fresh: zone 2 |^rail: .* of 60$' "$tmp/$name.log"; then exit 1; fi
done
# Two does before the fire, then a full stag and two does. Retain
# 18 + 10 from the stag. With 9 still hanging the next doe can add
# only 15 + 6. Take from the older batch first, even across a reload.
winter=("${hunt[@]}" --winter-store 10)
run kitchen 6000 "${winter[@]}"
awk '/^rail:/ {if ($5 > $8 || $8 != 30) bad=1; if ($5 > prev) cuts=cuts " " ($5-prev); prev=$5}
     END {if (bad || cuts!=" 15 15 28 21 25") exit 1}' "$tmp/kitchen.log"
grep -q '0 deer salted, 5 not, 196 lb of meat lost' "$tmp/kitchen.log"
grep -q 'cooked from 79 meat,' "$tmp/kitchen.log"
older=$(awk '/^cuts: .* stored 28 carried 0 / {print $NF; exit}' "$tmp/kitchen.log")
[[ $older -gt 0 ]]
grep -q "stored 9 carried 0 aboard 0 oldest tick $older$" "$tmp/kitchen.log"
grep -q "stored 30 carried 0 aboard 0 oldest tick $older$" "$tmp/kitchen.log"
lift=$(awk -v stamp="$older" '/^cuts: .* stored 24 carried 6 / && $NF==stamp {print $2; exit}' "$tmp/kitchen.log")
[[ $lift -gt 0 ]]
run lift "$((lift + 1))" "${winter[@]}"
grep -q '3 Emma .*taking 6 meat to the pot' "$tmp/lift.log"
run served "$((5999 - lift))" --load "$tmp/lift.castle"
grep -q "stored 24 carried 6 aboard 0 oldest tick $older$" "$tmp/served.log"
younger=$(awk '/^cuts: .* stored 21 carried 0 / {print $NF; exit}' "$tmp/served.log")
[[ $younger -gt $older ]]
cmp "$tmp/kitchen.castle" "$tmp/served.castle"
rm -r "$tmp"
echo "Fresh meat passed. Oldest first, job change, reload, full rail, bow return, receiving sites and winter kitchen."
