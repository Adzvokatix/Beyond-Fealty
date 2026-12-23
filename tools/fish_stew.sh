#!/usr/bin/env bash
# Twelve fish on the square. Restart with the first pair in the cook's
# hands, check the first mixed batch and follow the last pair into the pot.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Kitchen logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers 2 \
        --days "$(awk -v t="$seconds" 'BEGIN {printf "%.15f", t/1440}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
start=(--world-deer --households --square 1222 1050 0 --supply fish 12)
run full 720 "${start[@]}" &
first=$!
run lift 634 "${start[@]}"
grep -q '^supplied 12 fish' "$tmp/lift.log"
grep -q '^fish: 10 stored, 0 put in the pot' "$tmp/lift.log"
grep -q 'taking 2 fish to the pot' "$tmp/lift.log"
run restart 86 --load "$tmp/lift.castle"
wait "$first"
cmp "$tmp/full.castle" "$tmp/restart.castle"
grep -q '^fish: 10 stored, 2 put in the pot' "$tmp/full.log"
grep -Eq '^camp: .* cooked from [0-9]+ meat, [1-9][0-9]* vegetables,' "$tmp/full.log"
# Follow the remainder through successive meals. No hunters have
# permission to add more fish to the store in this run.
run later 3600 --load "$tmp/full.castle"
grep -q '^fish: 0 stored, 12 put in the pot' "$tmp/later.log"
grep -E '^fish:|^state:' "$tmp/later.log"
echo 'PASS the cook carried six pairs from the store and a restart in transit matched'
rm -rf "$tmp"
