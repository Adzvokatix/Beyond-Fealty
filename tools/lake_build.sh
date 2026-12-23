#!/usr/bin/env bash
# Raise both orientations from a bare square, then take just one down.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Lake construction logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 hours=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --fishing-stats \
        --days "$(awk -v h="$hours" 'BEGIN {printf "%.15f",h/24}')" \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -8 "$tmp/$name.log"; return 1; }
}
pair=(--world-deer --households --square 1786 820 0
      --later 0.05 fisher-hut 1802 798 0 --later 0.2 fisher-hut 1811 800 7)
run full 168 "${pair[@]}" &
first=$!
# The campaign starts at 07:00 on day 19. Interrupt the rear
# slope at 16:00 on day 23, with the ladder still in service.
run work 105 "${pair[@]}" --who --log-hours 4
grep -q "thatching the fisher's hut" "$tmp/work.log"
grep -Eq '^lake lot: 3 house 2 (ROOFING|TRIMMING) .* fitted TRUE' "$tmp/work.log"
run restart 63 --load "$tmp/work.castle"
wait "$first"
cmp "$tmp/full.castle" "$tmp/restart.castle"
run walk 0 --load "$tmp/full.castle" --lake-walk
grep -q '^lake walk: PASS 2 huts, 48 exact legs' "$tmp/walk.log"
cmp "$tmp/full.castle" "$tmp/walk.castle"
grep -q '^lake lot: 2 house 1 STANDING .* logs 5/ 5 sheaves 27/ 27 owner 0 marked FALSE fitted FALSE' "$tmp/full.log"
grep -q '^lake lot: 3 house 2 STANDING .* logs 5/ 5 sheaves 27/ 27 owner 0 marked FALSE fitted TRUE' "$tmp/full.log"
grep -q '^fish supply: stored 0 carried 0 carts 0 pot 0$' "$tmp/full.log"
test "$(grep -c '^hut menu: [23] orders 1 MARK_HOVEL$' "$tmp/full.log")" = 2
if grep -q '^housing:' "$tmp/full.log"; then
    echo "A fisher's hut entered the family housing report"
    exit 1
fi
echo "Two huts stood after identical uninterrupted and restarted builds."
run removal 96 --load "$tmp/full.castle" --raze 1 0.2
grep -q '^raze: house 1 of 2 marked for razing' "$tmp/removal.log"
grep -q '^razed: 1 taken down; 2 logs and 13 sheaves came back to the stores' "$tmp/removal.log"
test "$(grep -c '^lake lot:' "$tmp/removal.log")" = 1
grep -q '^lake lot: 3 house 1 STANDING .* fitted TRUE' "$tmp/removal.log"
run reuse 1 --load "$tmp/removal.castle" --later 0.05 fisher-hut 1802 798 0
grep -q 'hut reserved at zone 2 facing 0' "$tmp/reuse.log"
grep -q '^lake lot: 3 house 1 STANDING .* fitted TRUE' "$tmp/reuse.log"
run turn 96 --load "$tmp/full.castle" --raze 2 0.2
run reclaim 1 --load "$tmp/turn.castle" --later 0.05 fisher-hut 1811 800 7
grep -q 'hut reserved at zone 3 facing 7' "$tmp/reclaim.log"
grep -q '^lake lot: 2 house 1 STANDING .* fitted FALSE' "$tmp/reclaim.log"
echo "Removal of either hut released its ground and left the other one standing."

# Keep the outer checksum valid. The diagonal walls are replayed
# from this record, so neither an unpaid frame nor a fictitious
# resident can be accepted.
python3 tools/lake_reject.py building "$tmp"
echo "Rejected six inconsistent building records."
rm -rf "$tmp"
