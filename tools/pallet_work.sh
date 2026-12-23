#!/bin/bash
# The household and the stockhand should both lay actual straw at
# the right bed. Keep the ordinary clock for all restart comparisons.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Pallet runs kept in $tmp" >&2' ERR
run() {
    local name=$1
    shift
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-3}" --time 7 \
        --log-hours 24 --pallet-stats --save "$tmp/$name.castle" "$@" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# Raise the store and the first row together. Some people already
# have a roof when the square opens for making beds.
run yard --households --square 1222 1050 0 --stockyard-box 1222 1030.5 4 --paths-built \
    --time 23.5 --reserve straw 80 --later 7.95 housing-pull 1236 1050 1270 1050 2 \
    --days 0.3333333333 --yard-now
# Moving the tools to the store occupies some of the same hands.
# Allow the next morning's round, then check every bed in the new row.
seconds=1680
days=$(awk -v s="$seconds" 'BEGIN {printf "%.15f", s/1440}')
run self --load "$tmp/yard.castle" --days "$days" --no-rely-beds &
self=$!
run camp --load "$tmp/yard.castle" --days "$days" --save-pallet "$tmp/camp"
run street --load "$tmp/camp.castle" --later 0 housing-pull 1270 1050 1304 1050 2 \
    --days 0.0104166666667 --yard-now
run indoor --load "$tmp/street.castle" --days "$days" --save-pallet "$tmp/indoor"
wait "$self"

# Reconstruct the ledger independently of the arrival order. Beds
# made on the same step share the one change in the colony total.
python3 - "$tmp" <<'PY'
from collections import Counter
from pathlib import Path
import sys

directory = Path(sys.argv[1])
for run, required in [('camp', {'HELP_CAMP', 'OWN_CAMP', 'OWN_HOUSE'}),
                      ('indoor', {'HELP_HOUSE'}), ('self', {'OWN_HOUSE', 'OWN_CAMP'})]:
    strokes, paid, kinds = {}, Counter(), set()
    lines = (directory / (run + '.log')).read_text().splitlines()
    for line in lines:
        if line.startswith('pallet straw:'):
            row = line.split()
            paid[int(row[3])] += int(row[9]) - int(row[7])
        if not line.startswith('pallet work:'):
            continue
        row = line.split()
        tick, _, worker, resident, house, straw = map(int, row[3:14:2])
        phase = float(row[19])
        kind = ('OWN' if worker == resident else 'HELP') + ('_HOUSE' if house else '_CAMP')
        kinds.add(kind)
        if kind != row[-1] or straw not in (1, 2) or not 0 <= phase <= 1:
            sys.exit('Invalid work at ' + line)
        if resident in strokes:
            last, old, who, where, amount = strokes[resident]
            if (tick, worker, row[25:34], straw) != (last + 1, who, where, amount) or phase < old:
                sys.exit('The load or its sleeping place changed at ' + line)
        elif phase >= 0.45:
            sys.exit('Missing lift at ' + line)
        strokes[resident] = tick, phase, worker, row[25:34], straw
    expected = Counter()
    for tick, phase, worker, place, straw in strokes.values():
        if phase < 0.9:
            sys.exit(f'{run} stopped before the final press at tick {tick}')
        expected[tick + 1] += straw
    if not required <= kinds or (run == 'self' and kinds != required) or paid != expected:
        sys.exit(f'{run} {kinds} charged {paid}, expected {expected}')
    beds = 15 if run == 'indoor' else 27
    end = next(line for line in reversed(lines) if line.startswith('beds:'))
    if not end.startswith('beds: 27 of 27 have one, '):
        sys.exit(f'{run} still missing beds after the morning round: {end}')
    if len(strokes) != beds or sum(paid.values()) != 2 * beds:
        sys.exit(f'{run} expected {beds} double-sheaf beds, got {len(strokes)} from {sum(paid.values())}')
    print(f'{run} made {len(strokes)} beds from {sum(paid.values())} sheaves')
PY

resume() {
    local source=$1 kind=$2 pose=$3 duration=$4 seconds
    seconds=$(awk -v kind="$kind" -v pose="$pose" \
        '/^pallet frame:/ && $3==kind && $4==pose {print $8; exit}' "$tmp/$source.log")
    test -n "$seconds"
    run "$kind" --load "$tmp/$source-$kind-$pose.castle" \
        --days "$(awk -v s="$seconds" -v d="$duration" 'BEGIN {printf "%.15f", (d-s)/1440}')"
    # The paused pose must also survive, even if the same final bed
    # could be reached from a different point in the stroke.
    local tick
    tick=$(awk '/^pallet work:.* second 0 /{print $4; exit}' "$tmp/$kind.log")
    test -n "$tick"
    diff <(grep "^pallet work: tick $tick " "$tmp/$source.log" | sed "s/ second $seconds / second 0 /") \
         <(grep "^pallet work: tick $tick " "$tmp/$kind.log")
    cmp "$tmp/$source.castle" "$tmp/$kind.castle"
}
resume camp OWN_HOUSE LATE "$seconds"
resume camp HELP_CAMP EARLY "$seconds"
resume indoor HELP_HOUSE MID "$seconds"
echo "Resident, camp delivery and household delivery all matched after restart."
rm -rf "$tmp"
