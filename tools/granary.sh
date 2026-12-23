#!/bin/bash
# A farmstead's granary, beside a path that runs with the grid and beside
# one at 45 degrees. The player orders it. Its crew raises it from the posts
# to the thatch. Porters hand the seed in at the hatch, from the ground.
# Ordered down, it is emptied before the first sheaf comes off.
# Each course is run once straight through and once from save to save.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
bin=${BIN:-./bin}
tmp=$(mktemp -d)
trap 'echo "Granary runs kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "$bin/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-2}" --log-hours 12 --pile-map --granary-stats \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" --save "$tmp/$name.castle" \
        "$@" >"$tmp/$name.log" 2>&1 || { tail -5 "$tmp/$name.log"; return 1; }
}
fail() { echo "FAIL $*" >&2; echo "Granary runs kept in $tmp" >&2; exit 1; }
band=(--day 22 --time 7 --households)
grid=("${band[@]}" --square 1222 1050 0 --later 2 stockpile-box 1210 1050 0 --later 2.1 farmstead 1210 1050)
# Designate the diagonal farm before the first sack leaves the cart.
# Otherwise both sacks can reach camp first and only one is requested
# by a single farm. This test follows both into the raised store.
turned=("${band[@]}" --square 1222 1050 1 --later 1.5 stockpile-box 1222 1066 1 --later 1.6 farmstead 1222 1066)

# A sack is between the pile and the hatch when the player acts. Find
# the actual carrier and pickup in the straight run. The first duty on
# reload proves that the save caught a load already in hand.
seed_delivery() {
    local way=$1 x=$2 y=$3 roof=$4 stands=$5 pickup hand name check
    read -r pickup hand name < <(awk '/^duty: .* WALKING taking [0-9]+ seed grain to the granary$/ {
        print $2, $4, $5; exit
    }' "$tmp/$way.log") || fail "$way: no walk with seed grain to the hatch"
    (( roof < pickup && pickup < stands )) || fail "$way: pickup outside the two saves"
    run "$way-sack" "$((pickup - roof))" --load "$tmp/$way-roof.castle"
    run "$way-again" "$((stands - pickup))" --load "$tmp/$way-sack.castle" --duty-stats
    grep -q "^duty: 0 s $hand .* WALKING taking [0-9][0-9]* seed grain to the granary$" "$tmp/$way-again.log" ||
        fail "$way: nobody held the seed on reload"
    cmp "$tmp/$way-stands.castle" "$tmp/$way-again.castle" || fail "$way: the delivery changed on reload"
    run "$way-trade" "$((stands - pickup))" --load "$tmp/$way-sack.castle" --later 0 job "$hand" Gatherer
    grep -Fq "h: $name is now gatherer" "$tmp/$way-trade.log" || fail "$way: the porter did not change trade"
    run "$way-cancel" "$((4680 - pickup))" --load "$tmp/$way-sack.castle" --later 0 no-granary "$x" "$y"
    grep -q "farmstead 2's is gone, not a block of it left standing" "$tmp/$way-cancel.log" ||
        fail "$way: taking it down during a delivery left the building standing"
    for check in again trade cancel; do
        awk -v mode="$check" '
            $1 == "pile" && ($4 == "SEED_GRAIN" || $4 == "VEGETABLE_SEED") {
                if ($3 != (mode == "cancel" ? "GROUND" : "CRIB")) bad = 1
                seed[$4] += $5
            }
            END {exit (bad || seed["SEED_GRAIN"] != 60 || seed["VEGETABLE_SEED"] != 20)}
        ' "$tmp/$way-$check.log" || fail "$way $check: wrong seed count or storage after interruption"
    done
    echo "$way: $name carried seed at ${pickup}s. Reload, trade change and removal preserved all 60 and 20."
}

# Ordered on the second day and ordered down on the third. The four saves
# are of its frame, its roof, the seed in it and its roof coming off. Each
# is taken half way through that stage as the straight run had it.
course() {
    local way=$1 x=$2 y=$3 frame roof stands down
    shift 3
    run "$way" 4680 "$@" --duty-stats --later 30 granary "$x" "$y" --later 56 no-granary "$x" "$y"
    read -r frame roof down < <(awk '
        function half(a, b) {return 30 * int((a + b) / 60)}
        /^granary: [0-9]+ s house / {
            stage = $6 ($7 == "(to" ? " down" : ""); sub(/;.*/, "", stage)
            if (stage != last) {start[stage] = $2; if (last != "") finish[last] = $2; last = stage}
        }
        END {print half(start["FRAMING"], finish["FRAMING"]), half(start["ROOFING"], finish["ROOFING"]),
                   half(start["ROOFING down"], finish["ROOFING down"])}' "$tmp/$way.log")
    stands=3300
    run "$way-frame" "$frame" "$@" --later 30 granary "$x" "$y"
    run "$way-roof" $((roof - frame)) --load "$tmp/$way-frame.castle"
    run "$way-stands" $((stands - roof)) --load "$tmp/$way-roof.castle"
    run "$way-down" $((down - stands)) --load "$tmp/$way-stands.castle" --later 1 no-granary "$x" "$y"
    run "$way-gone" $((4680 - down)) --load "$tmp/$way-down.castle"
    grep -q '^granary: at farmstead 2 FRAMING, [1-9]' "$tmp/$way-frame.log" || fail "$way: no frame in the first save"
    grep -q '^granary: at farmstead 2 ROOFING, ' "$tmp/$way-roof.log" || fail "$way: no roof in the second save"
    grep -q '^granary: at farmstead 2 STANDING, .* holds .*seed grain' "$tmp/$way-stands.log" ||
        fail "$way: no seed in the third save"
    grep -q '^granary: at farmstead 2 ROOFING, to come down, ' "$tmp/$way-down.log" ||
        fail "$way: its roof is not coming off in the fourth save"
    cmp "$tmp/$way.castle" "$tmp/$way-gone.castle" || fail "$way: the saves part from the straight run"
    seed_delivery "$way" "$x" "$y" "$roof" "$stands"
}

# What the straight run's log says of the crew, the porters and the walls.
crew() {
    python3 - "$1" "$tmp/$1.log" <<'PY'
import re
import sys

way, path = sys.argv[1:]
lines = open(path).read().splitlines()


def need(ok, what):
    if not ok:
        sys.exit(f'FAIL {way}: {what}')


stages, holds, gone = [], [], None
for line in lines:
    if m := re.match(r'granary: (\d+) s house \d+ ([A-Z]+)( \(to come down\))?((?: [A-Z][a-z]+)*); *(\d+) of (\d+) blocks, '
                     r'logs (\d+) of (\d+), sheaves (\d+) of (\d+)', line):
        stages.append((int(m[1]), m[2], bool(m[3]), m[4].split(), *map(int, m.groups()[4:])))
    elif m := re.match(r'granary: (\d+) s farmstead \d+ holds (.*?), (\d+) of (\d+) places open', line):
        holds.append((int(m[1]), m[2], int(m[3])))
    elif m := re.match(r"granary: (\d+) s farmstead \d+'s is gone, not a block of it left standing", line):
        gone = int(m[1])
ordered = next(int(float(m[1]) * 60) for m in (re.match(r'later, after ([\d.]+) h: granary ordered at', x) for x in lines) if m)
down = next(int(float(m[1]) * 60) for m in (re.match(r'later, after ([\d.]+) h: granary ordered down', x) for x in lines) if m)
need(stages[0][:5] == (ordered, 'GROUND', False, [], 0), f'something stood at the order: {stages[0]}')
up = [s for s in stages if not s[2]]
names = [k for k, s in enumerate(up) if k == 0 or s[1] != up[k - 1][1]]
need([up[k][1] for k in names] == ['GROUND', 'FRAMING', 'WALLING', 'ROOFING', 'TRIMMING', 'STANDING'],
     f'its stages were {[up[k][1] for k in names]}')
stands = up[-1][0]
need(all(up[k][3] for k in names[1:-1]), 'a stage began with nobody at work on it')
need(max(len(s[3]) for s in stages) <= 4, 'more than four at work on it')
need(up[-1][6] == up[-1][7] > 0 and up[-1][8] == up[-1][9] > 0, f'it stands short of its materials: {up[-1]}')
need(any('seed grain' in h[1] and 'vegetable seed' in h[1] and h[2] == 6 for h in holds if stands < h[0] < down),
     'no seed was carried in')
empty = next((h[0] for h in holds if h[0] >= down and h[1] == 'nothing'), None)
first_off = next((s[0] for s in stages if s[2] and s[4] < s[5]), None)
need(empty and first_off and gone and down <= empty <= first_off < gone,
     f'ordered down at {down}, empty at {empty}, first block off by {first_off}, gone at {gone}')
report = next(x for x in lines if x.startswith('granary crews:'))
m = re.match(r'granary crews: (\d+) serf-seconds at work, (\d+) up its ladder, (\d+) within its walls, .*; '
             r"(\d+) serf-seconds of anybody's within its walls", report)
need(m and int(m[1]) > 300 and int(m[2]) > 100 and m[3] == m[4] == '0', report)
seed = [x.split() for x in lines if x.startswith('pile ')]
for kind, expected in (('SEED_GRAIN', 60), ('VEGETABLE_SEED', 20)):
    need(sum(int(s[4]) for s in seed if s[3] == kind) == expected, f'wrong {kind} total when it came down')
print(f'{way}: raised in {(stands - ordered) / 60:.1f} hours, emptied in {empty - down} s, gone {(gone - down) / 60:.1f} '
      'hours after the order. Nobody was within its walls.')
PY
}

# What the harvest run's log says of the grain: in at the hatch by hand, and
# out of it by the cook, as many as went to the pot.
corn() {
    python3 - "$tmp/harvest.log" <<'PY'
import re
import sys

had, carried_in, to_pot = 0, 0, 0
lines = open(sys.argv[1]).read().splitlines()
for line in lines:
    if m := re.match(r'granary: \d+ s farmstead \d+ holds (.*?), \d+ of \d+ places open(.*)', line):
        grain = int(n[1]) if (n := re.search(r'(\d+) grain', m[1])) else 0
        carried_in += max(0, grain - had)
        if n := re.search(r'taking (\d+) grain to the pot', m[2]):
            if had - grain != int(n[1]):
                sys.exit(f'FAIL harvest: {n[1]} grain to the pot, {had - grain} out of the granary: {line}')
            to_pot += had - grain
        had = grain
walls = next(x for x in lines if x.startswith('granary crews:'))
if not carried_in or not to_pot:
    sys.exit(f'FAIL harvest: {carried_in} grain into the granary and {to_pot} out of it into the pot')
if not walls.endswith(" 0 serf-seconds of anybody's within its walls"):
    sys.exit(f'FAIL harvest: {walls}')
print(f'harvest: {carried_in} grain carried in, {to_pot} of it taken to the pot. Nobody was within its walls.')
PY
}

course grid 1210 1050 "${grid[@]}" &
p1=$!
course turned 1222 1066 "${turned[@]}" &
p2=$!

# The order refused leaves the game as it is without one.
run held 1890 "${grid[@]}" --no-granary --later 30 granary 1210 1050 &
p3=$!
run plain 1890 "${grid[@]}" &
p4=$!

# A harvest beside the path at 45 degrees: into the granary, and out of it
# into the pot.
run harvest 31200 --day 5 --time 7 --households --reserve grain 10 --square 1222 1050 1 \
    --later 7 stockpile-box 1222 1066 1 --later 7.1 farmstead 1222 1066 --later 30 granary 1222 1066 --duty-stats &
p5=$!

# The first stall is cleaned while the granary is part built. Save as the
# load leaves the bed, and again with it spilled on the grass.
stable=("${band[@]}" --square 1222 1050 0 --later 0.05 path 1198.5 1044 1198.5 1056 --later 0.1 stable-box 1206.5 1050 2
        --later 2 stockpile-box 1234 1063 1 --later 2.1 farmstead 1234 1063 --later 30 granary 1234 1063)
bedding() {
    local cleaner left again
    run night 2640 "${stable[@]}"
    run dawn 600 --load "$tmp/night.castle" --dressing-stats --save-dressing "$tmp/work"
    left=$(awk '/^dressing frame: OUTBOUND / {print 600-$7; exit}' "$tmp/dawn.log")
    run outbound "$left" --load "$tmp/work-OUTBOUND.castle" --dressing-stats
    cmp "$tmp/dawn.castle" "$tmp/outbound.castle" || fail "a loaded shovel beside a part-built granary: the save parts"
    cleaner=$(awk '/^cleanout work: .*full TRUE / {print $8; exit}' "$tmp/dawn.log")
    run spill "$left" --load "$tmp/work-OUTBOUND.castle" --later 0.0333333 job "$cleaner" Gatherer \
        --dressing-stats --save-dressing "$tmp/rescue"
    again=$(awk -v t="$left" '/^dressing frame: RECOVER / {print t-$7; exit}' "$tmp/spill.log")
    run rescue "$again" --load "$tmp/rescue-RECOVER.castle" --dressing-stats
    cmp "$tmp/spill.castle" "$tmp/rescue.castle" || fail "a spill beside a part-built granary: the save parts"
    for name in outbound rescue; do
        awk '/^granary: [0-9]+ s house / {sub(/^.*; */, ""); if (!seen++) part = $1 > 0 && $1 < $3; whole = $1 == $3}
             END {exit !(part && whole)}' "$tmp/$name.log" || fail "$name: its crew did not finish the granary"
        #  (two stalls cleaned: two loads on the heap, none on the way and none on the grass)
        awk '/^dressing stock:/ {fresh=$8; ready=$10; incoming=$18; loose=$20}
             END {exit !(fresh==2 && !ready && !incoming && !loose)}' "$tmp/$name.log" ||
            fail "$name: the used bedding did not reach the heap once"
    done
    echo "A loaded shovel and a spill were saved beside a part-built granary. Both came to the heap once and its crew finished it."
}
bedding &
p6=$!

for p in $p1 $p2 $p3 $p4 $p5 $p6; do wait "$p"; done
crew grid
crew turned
corn
grep -q '^later, after 30.0 h: .*granaries are held off' "$tmp/held.log" || fail "the order was taken with --no-granary"
cmp "$tmp/held.castle" "$tmp/plain.castle" || fail "an order refused changed the game"
echo "Refused with --no-granary, and the game is as it was."
