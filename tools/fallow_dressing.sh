#!/bin/bash
# A short boarded yard, two occupied stalls and a four-section fallow.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Fallow dressing runs kept in $tmp" >&2' ERR
run() {
    local name=$1
    shift
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-3}" --log-hours 6 \
        --stable-stats --dressing-stats --duty-stats --pile-map --save "$tmp/$name.castle" \
        "$@" >"$tmp/$name.log" 2>&1 || { tail -5 "$tmp/$name.log"; return 1; }
}

# A path limits the stable to two bays. Save before their first clean.
run night --day 22 --time 7 --households --square 1222 1050 0 \
    --later 0.05 path 1198.5 1044 1198.5 1056 --later 0.1 stable-box 1206.5 1050 2 \
    --later 2 stockpile-box 1234 1063 1 --later 2.1 farmstead 1234 1063 --days 1.84
grep -q '^the stable: its building and its pen stand .*2 in its stalls' "$tmp/night.log"
read -r x y < <(awk '/^field: .* bays 4 .* REST_GRASS$/ {print $6, $7; exit}' "$tmp/night.log")
run season --load "$tmp/night.castle" --days 4.5 --save-dressing "$tmp/work"
# The lift can fit between the once-a-second duty samples. Inspect
# the saved strip at the first scoop, before a single load is taken.
run cut --load "$tmp/work-SCOOP.castle" --days 0
grep -q '^cut: 3 strip 1 .* mown 112 of 112 .* hay 2 .* cleared TRUE$' "$tmp/cut.log"
grep -q '^dressing work: .* section 1 full FALSE ' "$tmp/cut.log"
grep -q '^dressing stock: .* carried 0 applied 0 ' "$tmp/cut.log"

# Interrupt a loaded shovel between the stall and the gate, before
# anything reaches the heap. Let a different hand recover that bay.
read -r cleaner bay < <(awk '/^cleanout work: .*full TRUE / {print $8,$12;exit}' "$tmp/season.log")
run dropped --load "$tmp/work-OUTBOUND.castle" --days 0.08333333333333 \
    --later 0.0333333 job "$cleaner" Gatherer --save-dressing "$tmp/rescue"
grep -q '^later, .* is now gatherer' "$tmp/dropped.log"
awk -v first="$cleaner" -v bay="$bay" '
    /^dressing stock:/ && $19 == "spilled" && $20 == 1 && $8 == 0 {spill=1}
    /^cleanout work:/ && spill && $12 == bay && $8 != first && $14 == "FALSE" && $16 >= 0 {lift=$8}
    /^cleanout work:/ && $8 == lift && $12 == bay && $14 == "TRUE" && $16 >= 0 {tip=1}
    /^dressing stock:/ {fresh=$8; ready=$10; loose=$20; incoming=$18}
    END {exit !(spill && tip && fresh==2 && !ready && !loose && !incoming)}' "$tmp/dropped.log"

hand=$(awk '/^dressing work: .* full TRUE / {print $8; exit}' "$tmp/season.log")
test -n "$hand"
run trade --load "$tmp/work-CARRY.castle" --days 0.25 --later 0.05 job "$hand" Forester &
trade=$!
run newlot --load "$tmp/work-CARRY.castle" --days 0.25 --later 0.05 stockpile-box "$x" "$y" 0
wait "$trade"
grep -q '^later, .* is now forester' "$tmp/trade.log"
grep -q '^later, .*stockpile put down:' "$tmp/newlot.log"
awk -v x="$x" -v y="$y" '/^field: .* strip 1 / && ($6 != x || $7 != y) {moved=1}
    END {exit !moved}' "$tmp/newlot.log"

# Each clean must start a loaded walk and each tip must end one.
# Match new spadefuls to real workers and throws. Every other change
# transfers a load between the heap, the shovel, the ground and the crop.
python3 - "$tmp" <<'PY'
from collections import Counter
from pathlib import Path
import sys

for run in ('season', 'trade', 'newlot'):
    strokes, outbound, tips = set(), set(), set()
    loads, stock = [], []
    scoop, spread = set(), set()
    hay = None
    for line in (Path(sys.argv[1]) / (run + '.log')).read_text().splitlines():
        row = line.split()
        if line.startswith('stall work at ') and ' mucking ' in line:
            strokes.add((int(row[3]), row[6]))
        elif line.startswith('cleanout work:'):
            # On this flat site the trough is a half-metre step above
            # the yard. A detour between horses must stay on the grass.
            if (row[9] != '2' or row[11] not in ('1', '2') or row[13] != 'TRUE'
                    or abs(float(row[-1]) - 16.25) > 0.1):
                sys.exit('Unexpected cleanout ' + line)
            (tips if float(row[15]) >= 0 else outbound).add((int(row[5]), row[7]))
        elif line.startswith('duty:') and 'walking to lift hay on strip 1' in line:
            hay = int(row[1])
        elif line.startswith('dressing work:'):
            if row[9:14:2] != ['2', '3', '1'] or (run == 'season' and hay is None):
                sys.exit('Unexpected work at ' + line)
            full = row[17] == 'TRUE'
            if full:
                loads.append(row[7])
            if float(row[19]) >= 0:
                (spread if full else scoop).add(int(row[15]))
        elif line.startswith('dressing stock:'):
            stock.append((int(row[5]), tuple(map(int, row[7::2]))))
    cleaned = {(s + 1, hand) for s, hand in strokes if (s + 1, hand) not in strokes}
    if cleaned != {(s, hand) for s, hand in outbound if (s - 1, hand) not in outbound}:
        sys.exit(f'{run} a sweep must lead straight into a loaded walk')
    if {(s + 1, hand) for s, hand in outbound if (s + 1, hand) not in outbound} != {
            (s, hand) for s, hand in tips if (s - 1, hand) not in tips}:
        sys.exit(f'{run} a worker must reach the rail before tipping')
    lifted = Counter(s for s, _ in cleaned)
    landed = Counter(s + 1 for s, hand in tips if (s + 1, hand) not in tips)
    paid = Counter()
    for (_, prev), (second, now) in zip(stock, stock[1:]):
        delta = tuple(b - a for a, b in zip(prev, now))
        if sum(delta) > 0:
            paid[second] = sum(delta)
        # Two hands may lift and tip in the same second.
        if delta[5:] != (lifted[second] - landed[second], 0) or (
                delta[0] - landed[second], *delta[1:5]) not in {
                    (0, 0, 0, 0, 0), (-prev[0], prev[0], 0, 0, 0),
                    (0, -1, 0, 1, 0), (0, 0, 0, -1, 1), (0, 0, 1, -1, 0), (0, 0, -1, 1, 0)}:
            sys.exit(f'{run} at {second}s: {prev} -> {now}')
    if paid != lifted or sum(landed.values()) != len(cleaned):
        sys.exit(f'{run} clean-outs {cleaned}, paid {paid}')
    if run == 'season':
        if not cleaned or any(stock[0][1]) or any(v[2] for _, v in stock):
            sys.exit('Expected occupied stalls, an empty initial heap and no spills')
        carry = next(v for _, v in stock if v[3])
    else:
        fresh, ready = carry[:2]
        dropped = (fresh, ready, 1, 0, 0, 0, 0)
        if [v for _, v in stock[:3]] != [carry, dropped] + ([carry] if run == 'trade' else []):
            sys.exit(f'{run} lost the interrupted load: {stock[:3]}')
        if run == 'newlot':
            if stock[-1][1] != dropped or spread:
                sys.exit('Treated the displaced plot')
            continue
        if loads[0] == loads[-1]:
            sys.exit('No new worker took over the abandoned load')
    if scoop != spread or spread != {1, 2, 3, 4} or stock[-1][1][2:] != (0, 0, 4, 0, 0):
        sys.exit(f'{run} scooped {scoop}, spread {spread}, final stock {stock[-1]}')
print('All four sections dressed after haymaking. Reassignment recovered the load and replanning freed the field.')
PY

resume() {
    local stage=$1 frames=$2 prefix=$3 finish=$4 seconds=$5 remaining
    remaining=$(awk -v stage="$stage" -v t="$seconds" \
        '/^dressing frame:/ && $3 == stage {printf "%.15f", (t-$7)/1440; exit}' "$tmp/$frames.log")
    test -n "$remaining"
    run "$stage" --load "$tmp/$prefix-$stage.castle" --days "$remaining"
    cmp "$tmp/$finish.castle" "$tmp/$stage.castle"
}
# Compare the short trips at dawn without replaying the season three times.
run dawn --load "$tmp/night.castle" --days 0.25
for stage in SWEEP OUTBOUND TIP; do
    resume "$stage" season work dawn 360
done
resume RECOVER dropped rescue dropped 120
for stage in SCOOP CARRY SPREAD APPLIED; do
    resume "$stage" season work season 6480
done
echo "Eight restarts matched from the first stall sweep to the treated stubble."
rm -rf "$tmp"
