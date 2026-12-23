#!/bin/bash
# Seed 1. Exercise the short frontage and a real shortage during roofing.
# Run separately from the longer stockyard and playthrough checks.
set -eu
cd "$(dirname "$0")/.."
BIN=${BIN:-./bin}
work=$(mktemp -d)
trap 'echo "Camp terrace logs kept in $work" >&2' ERR

slope=(--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13
       --cooks 1 --square 840 840 1 --stockpile-box 831.4 848.6 1)
general=("${slope[@]}" --gatherers 4 --foresters 3)
camp=("${general[@]}" --lumber-yard 831.4 848.6)
pull=(--later 0.1 housing-pull 819 846 833 860 2)
dry=("${camp[@]}" "${pull[@]}" --porters 0 --hunters 5 --supply stone 24)
run() {
    local name=$1
    shift
    "$BIN/colony_run" "$@" --log-hours 24 --box-stats --turn-stats --level-stats > "$work/$name" 2>&1
}

# Keep four independent runs at most. Three ordinary houses precede the
# fourth plan, which puts the bay on the right at the same uphill frontage.
{
    run control "${camp[@]}" "${pull[@]}" --porters 2 --hunters 3 --days 0.2 --no-camp-terrace
    run mirror "${slope[@]}" --gatherers 3 --foresters 4 --porters 2 --hunters 3 \
        --later 0.05 housing-pull 851.25 840 869.25 822 2 \
        --later 0.1 housing-pull 833 860 819 846 2 --later 0.1 lumber-yard 831.4 848.6 \
        --wright-site 4 --days 16
} &
control=$!
{
    plain=("${pull[@]}" --porters 2 --hunters 3 --days 0.04)
    run plain "${general[@]}" "${plain[@]}"
    run withdrawn "${camp[@]}" "${plain[@]}" --later 0.1 no-lumber-yard 831.4 848.6
    run started "${general[@]}" "${plain[@]}" --later 0.11 lumber-yard 831.4 848.6
    run short "${camp[@]}" --porters 2 --hunters 3 --later 0.1 housing-pull 823 850 833 860 2 --days 14
} &
short=$!
# Fill the square's remaining slots before freeing the porters. Faster
# crews leave space here and a porter would use storage instead of the roof.
run straight "${dry[@]}" --later 192.01 supply-wood 120 --later 192.1 job 8 Porter --later 192.1 job 9 Porter --days 15 &
straight=$!
run paused "${dry[@]}" --days 8 --save "$work/roof.castle"
# A meal or a visit to the rack can change which porter arrives first.
# Find the first load, then save on that second with the terrace switch off.
orders=(--seed 1 --load "$work/roof.castle" --no-camp-terrace --later 0.01 supply-wood 120
        --later 0.1 job 8 Porter --later 0.1 job 9 Porter)
run first8 "${orders[@]}" --days 0.1 --watch 8 1 144 &
first8=$!
run first9 "${orders[@]}" --days 0.1 --watch 9 1 144
wait "$first8"
read -r porter second elapsed remaining < <(awk '
    /^watch: .*carrying straw to a hovel being built/ && (!at || $2 < at) {
        at = $2
        who = FILENAME == ARGV[1] ? 8 : 9
    }
    END { if (at) printf "%d %d %.10f %.10f\n", who, at, at / 1440, 7 - at / 1440 }
' "$work/first8" "$work/first9") || { echo "FAIL: no porter carrying straw in $work" >&2; exit 1; }
run carrying "${orders[@]}" --days "$elapsed" --watch "$porter" "$second" "$second" --save "$work/load.castle"
run resumed --seed 1 --load "$work/load.castle" --days "$remaining" &
resumed=$!
run removed --seed 1 --load "$work/roof.castle" --raze 1 0.1 --days 5
for job in "$control" "$short" "$straight" "$resumed"; do wait "$job"; done

require() {
    if ! grep -Eq "$2" "$work/$1"; then
        echo "FAIL in $1, expected $2. See $work/$1" >&2
        exit 1
    fi
}
require control '^  level: hovel 1 .*as made: .* of 1926 columns,'
require plain '^state: [0-9a-f]+'
diff -u <(grep '^state:' "$work/plain") <(grep '^state:' "$work/withdrawn")
require started '^later, .*lumber yard designated: stockpile 2'
for name in plain started; do
    require "$name" '^  level: hovel 1 \(GROUND,'
    if grep -q '^lumber camp hovel' "$work/$name"; then
        echo "FAIL: unexpected conversion of an ordinary house in $work/$name" >&2
        exit 1
    fi
done
diff -u <(grep '^  level: hovel 1 ' "$work/plain") <(grep '^  level: hovel 1 ' "$work/started")
require mirror '^housing: 4 standing,'
require mirror '^camp bay at the end: RIGHT_BAY, courses (18|20), .*fitted terrace$'
require mirror '^lumber camp hovel at the end: STANDING, residents [1-9][0-9]* [1-9][0-9]*, beds 1 1$'
require mirror '^  level: hovel 4 .*level with its path at its door; as made: [1-9][0-9]* cut [1-9][0-9]* filled'
require mirror '^  house 4 .* 0 not at its pad.s level.* 0 with something growing over.*in a wall as drawn 0;.*to its bed: FOUND, 0 points of it in a wall; to its second bed: FOUND, 0 points of it in a wall'
require mirror '^gables raised: 2$'
require mirror '^braced at the frame: .*on bay [1-9][0-9]*$'
require mirror '^wright impacts: .*unmatched 0, early 0$'
require mirror '^spare blocks on the floor: .*overdrawn 0$'
echo "PASS: the fourth house fits a right-hand bay and both bunks. Withdrawing the order preserves ordinary housing."
require paused '^  level: hovel 1 .*as made: .* of 1249 columns,'
# The two hunters waiting for bows can still make their own beds.
require paused '^beds: 13 of 13 have one,'
require paused '^housing: .*the roof .*wood 17 of 17, straw 0 of 31, .*waits for straw'
require paused '^camp bay at the end: .*courses 20, .*fitted terrace$'
require carrying '^watch: .*carrying straw to a hovel being built'
require carrying '^camp bay at the end: .*fitted terrace$'
require resumed '^direct site deliveries at the end: [1-9][0-9]* loads before a storehouse'
require removed '^razed: 1 taken down'
require removed '^housing: 0 standing, 0 being built'
require short '^later, .*housing pulled: 2\.83 m of path new, .*room for 1 hovels'
require short '^  level: hovel 1 .*\(4 of 4 laid\).*as made: [1-9][0-9]* cut [1-9][0-9]* filled'
for name in short straight resumed; do
    require "$name" '^camp bay at the end: .*fitted terrace$'
    require "$name" '^lumber camp hovel at the end: STANDING, residents [1-9][0-9]* [1-9][0-9]*, beds 1 1$'
    # As in turned_streets.sh, distinguish the final wall from the
    # future wall line while the frame is open. Report the latter.
    require "$name" "^  house 1 .* 0 not at its pad's level.* 0 with something growing over.*in a wall as drawn 0;( while its walls went up [0-9]+ more;)? a way"
    sed -n "s/^  house 1 .*; while its walls went up \\([0-9]*\\) more;.*/$name: \\1 serf-seconds on the wall line during construction/p" "$work/$name"
    require "$name" 'to its bed: FOUND, 0 points of it in a wall; to its second bed: FOUND, 0 points of it in a wall'
    require "$name" '^state: [0-9a-f]+'
done
diff -u <(grep '^state:' "$work/straight") <(grep '^state:' "$work/resumed")
diff -u <(grep '^direct site deliveries at the end:' "$work/straight") <(grep '^direct site deliveries at the end:' "$work/resumed")
echo "PASS: 1926 to 1249 columns, short frontage, both beds, razing and a day-eight thatch shortage"
grep '^watch:' "$work/carrying"
grep '^state:' "$work/resumed"
rm -rf "$work"
