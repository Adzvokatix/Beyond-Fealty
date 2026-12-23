#!/bin/bash
# Stop short of ripening and pick after reloading the same orchard.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Orchard logs kept in $tmp" >&2' ERR

run_orchard() {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" --pile-map --log-hours 3 \
        --save "$tmp/$name.castle" "$@" >"$tmp/$name.log" 2>&1 || { tail -5 "$tmp/$name.log"; return 1; }
}

run_orchard summer 5.6 --households --square 1222 1050 0 \
    --later 0.1 stockpile-box 1210 1050 0 --later 0.2 orchard 1210 1050
grep -q '^orchard: 2 trees 2 ripe 0 picking 0 stored 0$' "$tmp/summer.log"
run_orchard ripe 2.1 --load "$tmp/summer.castle"
grep -q '^colony: 27 in the band, 27 living,' "$tmp/ripe.log"
grep -q '^orchard: 2 trees 2 ripe 0 picking 0 stored [1-9]' "$tmp/ripe.log"
fruit=$(awk '/^orchard: 2 / {print $NF}' "$tmp/ripe.log")
# No other fruit picked or eaten during this first harvest. Count
# apples still on all the trees in reach immediately before and after.
apples_left() {
    awk -v h="$1" '/^food: day 25 / && $4 == h {sub(/.*apples left /,""); print $1+0}' "$tmp/ripe.log"
}
before=$(apples_left 0.0)
after=$(apples_left 12.0)
test -n "$before" && test -n "$after" || exit 1
test "$((before-after))" -eq "$fruit"
run_orchard mixed 0.001 --load "$tmp/ripe.castle" --later 0 no-orchard 1210 1050
grep -q 'mixed storage at stockpile 2' "$tmp/mixed.log"
if grep -q '^orchard:' "$tmp/mixed.log"; then exit 1; fi
test "$(awk '$1 == "pile" && $4 == "APPLES" {sum += $5} END {print sum+0}' "$tmp/mixed.log")" -eq "$fruit"
echo "Two trees yielded $fruit apples after a reload. All remained when the orchard returned to mixed use."
run_orchard spring 4 --day 2 --households --square 1222 1050 0 \
    --later 0.1 stockpile-box 1210 1050 0 --later 0.2 orchard 1210 1050 --supply apples 70 --reserve apples 5
# A winter target ordered after planting protects stores without
# taking back a tree. Both the order and the row must still be there
# after the next reload.
run_orchard trees 1 --load "$tmp/spring.castle" --later 0 winter-store 10
grep -q '^later, .*winter store 10 days$' "$tmp/trees.log"
run_orchard held 0.125 --load "$tmp/trees.castle"
grep -Eq '^food: .*\(held [1-9][0-9]*\.' "$tmp/held.log"
for name in spring trees held; do
    grep -q '^colony: 27 in the band, 27 living,' "$tmp/$name.log"
    grep -q '^apple rows: 2 young 3 planted 3$' "$tmp/$name.log"
done
echo "All three saplings and food held for winter survived a second reload."
rm -rf "$tmp"
