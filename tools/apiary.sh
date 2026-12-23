#!/bin/bash
# First summer on the standard household map. The orchard, the honey
# order and the keeper all go through the same commands as a player.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Apiary logs kept in $tmp" >&2' ERR

run_orchard() {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" --pile-map --log-hours 12 \
        --hive-stats --save "$tmp/$name.castle" "$@" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}

start=(--households --square 1222 1050 0 --reserve honey 10
       --later 0.1 stockpile-box 1210 1050 0 --later 0.2 orchard 1210 1050
       --later 0.3 apiary 1210 1050)
run_orchard spring 3 "${start[@]}" --save-apiary "$tmp/action"
grep -q '^apiary: 2 built TRUE skeps 2 occupied 2 cut 0 honey 2 wax 2$' "$tmp/spring.log"
for action in BIND_SKEP CARRY_SKEP CATCH_SWARM CHECK_COMB; do
    test -s "$tmp/action-$action.castle"
done
test "$(grep -c ' CATCH_SWARM at ' "$tmp/spring.log")" = 2
test "$(grep -c ' CHECK_COMB at ' "$tmp/spring.log")" = 2
echo "The keeper walked two empty skeps to two swarms and settled both."

run_orchard autumn 7 --load "$tmp/spring.castle"
run_orchard straight 10 "${start[@]}"
grep -q '^colony: 27 in the band, 27 living,' "$tmp/autumn.log"
grep -q '^apiary: 2 built TRUE skeps 2 occupied 2 cut 2 honey 6 wax 4$' "$tmp/autumn.log"
test "$(grep -c ' CUT_COMB at ' "$tmp/autumn.log")" = 2
cmp "$tmp/straight.castle" "$tmp/autumn.castle"
echo "Two cuts left six jars and four cakes. The day-three reload matched the ten-day save."

run_orchard mixed 0.125 --load "$tmp/autumn.castle" --later 0 no-orchard 1210 1050
grep -q 'mixed storage at stockpile 2' "$tmp/mixed.log"
if grep -q '^apiary:' "$tmp/mixed.log"; then exit 1; fi
awk '$1 == "pile" && $4 == "HONEY" {h += $5}
     $1 == "pile" && $4 == "WAX" {w += $5}
     END {exit !(h == 6 && w == 4)}' "$tmp/mixed.log"
echo "Mixed storage keeps both goods after the orchard is lifted."
rm -r "$tmp"
