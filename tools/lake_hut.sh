#!/usr/bin/env bash
# Reserve ground, keep the casting place and withdraw cleanly at a real lake.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Lake orders kept in $tmp" >&2' ERR

run() {
    local name=$1 hours=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 \
        --days "$(awk -v h="$hours" 'BEGIN {printf "%.15f",h/24}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}

start=(--world-deer --households --square 1786 820 0)
lots=(--later 0.05 fisher-hut 1802 798 0 --later 0.1 fisher-hut 1802 798 0
      --later 0.15 fisher-hut 1803 798 0 --later 0.2 fisher-hut 1811 800 7
      --later 0.25 fisher-hut 1802 798 4)
run survey 0.5 "${start[@]}" "${lots[@]}" --fishing-stats
test "$(grep -c '^hut menu: [23] orders 1 ORDER_FISHER_HUT$' "$tmp/survey.log")" = 2
grep -q 'hut reserved at zone 2 facing 0 blocks 784' "$tmp/survey.log"
grep -q 'hut reserved at zone 3 facing 7 blocks 760' "$tmp/survey.log"
test "$(grep -c 'hut refused: This lot overlaps land already in use' "$tmp/survey.log")" = 2
grep -q 'hut refused: .*needs a lake or pond' "$tmp/survey.log"

# Removing the earlier lot changes the run offsets of the later one.
# Both casts and the underlying stream of simulated events must survive.
run direct 1 "${start[@]}" "${lots[@]}" \
    --later 0.55 no-fisher-hut 1802 798 --later 0.6 no-fisher-hut 1811 800 \
    --later 0.7 fisher-hut 1802 798 0 --later 0.8 no-fisher-hut 1802 798 &
pid=$!
run resumed 0.5 --load "$tmp/survey.castle" \
    --later 0.05 no-fisher-hut 1802 798 --later 0.1 no-fisher-hut 1811 800 \
    --later 0.2 fisher-hut 1802 798 0 --later 0.3 no-fisher-hut 1802 798
wait "$pid"
test "$(grep -c 'hut withdrawn at zone 2' "$tmp/resumed.log")" = 2
grep -q 'hut withdrawn at zone 3' "$tmp/resumed.log"
cmp "$tmp/direct.castle" "$tmp/resumed.castle"
run control 1 "${start[@]}"
cmp "$tmp/control.castle" "$tmp/resumed.castle"
echo 'PASS straight and diagonal reservations, overlap, withdrawal, reuse and a clean restart'

# The square has its own menu. Add an ordinary stockpile to a copy
# with two lake orders, no bank, no catch and no reserve yet.
run orders 0.2 --load "$tmp/survey.castle" --fishing-stats --later 0.05 stockpile-box 1786 837 0
grep -q '^fish reserve: choices 2 on hand 0$' "$tmp/orders.log"
run closed 0.3 --load "$tmp/orders.castle" --fishing-stats \
    --later 0.05 no-fisher-hut 1802 798 --later 0.1 no-fisher-hut 1811 800
grep -q '^fish reserve: choices 0 on hand 0$' "$tmp/closed.log"
echo 'PASS stockpile fish orders between reserving and withdrawing the two lake lots'

run path 0.5 "${start[@]}" --later 0.05 path 1795 798 1809 798 --later 0.1 fisher-hut 1802 798 0
grep -q 'hut refused: Keep the hut off the path' "$tmp/path.log"
run hut 0.5 "${start[@]}" --later 0.05 fisher-hut 1802 798 0 --later 0.1 path 1795 798 1809 798 \
    --later 0.25 stockpile-box 1802 798 0 --later 0.3 housing-pull 1795 798 1809 798 2
grep -q 'the path stops at 1798.25 798.00' "$tmp/hut.log"
grep -q "stockpile refused: it overlaps the fisher's hut" "$tmp/hut.log"
grep -q "housing pull refused: the fisher's hut is in the way" "$tmp/hut.log"
echo 'PASS a prior path keeps its ground and a prior hut keeps its whole lot'

# Keep the envelope valid while changing the saved frontage, cast or
# occupied row. These must be rejected before terrain can be requested.
python3 tools/lake_reject.py survey "$tmp"
echo 'PASS six inconsistent shore orders rejected before walking'
rm -rf "$tmp"
