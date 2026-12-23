#!/bin/bash
# On one street a household moves indoors early enough to lend a camp bed.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Tent logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" "$@" \
        --who --log-hours 24 --turn-stats --box-stats --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
start=(--households --winter-store 10 --reserve meat 60 --square 1222 1050 0
       --housing-pull 1236 1050 1296 1050 2)
# Watch the actual exchange. Moving a tent for a plot can change
# which family gets a roof first, and which spare bed is taken.
days() { awk -v s="$1" 'BEGIN {printf "%.12f",s/1440}'; }
exchange() {
    awk '
    /^fold:/ {
        k=$5
        if ($15>$13) exit 1
        if ($7 && $9==2 && !$11 && $13 && !$15 && !start[k]) {
            start[k]=int($3/20)+1; who[k]=$7; beds[k]=$13
        }
        if (!start[k] || $13!=beds[k]) next
        if (!$7 && $9==3 && !$11 && $15==beds[k]) bound[k]=1
        if (bound[k] && $9==3 && $11>0 && $15+$11==beds[k]) taken[k]=1
        if (taken[k] && $9==1 && $7 && !$15 && !back[k]) back[k]=int($3/20)+1
        if (back[k] && !$7 && !$9 && $11 && !$15) {
            print k,who[k],beds[k],start[k],back[k]; exit
        }
    }
    ' "$@"
}

# A first hovel can free just one bed. Stop once a whole row has
# emptied and lent a pallet, even if the loan crosses a checkpoint.
span=2
from=("${start[@]}")
logs=()
for ((day=span; day<=12; day+=span)); do
    run "day$day" "$span" "${from[@]}" --tent-stats
    logs+=("$tmp/day$day.log")
    match=$(exchange "${logs[@]}")
    if [[ -n $match ]]; then break; fi
    from=(--load "$tmp/day$day.castle")
done
if [[ -z $match ]]; then
    echo "Expected a folded row, a borrowed pallet and a reopened shelter in the first 12 days" >&2
    false
fi
read -r row hand beds binding opening <<<"$match"
# Save on the first whole second inside each half of the job.
# These short branches are independent of the season comparison,
# which still saves on ground rebuilds and compares every byte.
replay() {
    local name=$1 target=$2
    local prior=$(((target-1)/(1440*span)*span))
    local from=("${start[@]}")
    if ((prior)); then from=(--load "$tmp/day$prior.castle"); fi
    run "$name" "$(days "$((target-prior*1440))")" "${from[@]}"
}
replay binding "$binding"
replay opening "$opening"
run tied "$(days 30)" --load "$tmp/binding.castle" --tent-stats
run raised "$(days 30)" --load "$tmp/opening.castle" --tent-stats
grep -q "^fold: .* row $row hand $hand stage 2 occupied 0 beds $beds " "$tmp/tied.log"
grep -q "^fold: .* row $row hand 0 stage 3 occupied 0 beds $beds rolls $beds " "$tmp/tied.log"
grep -q "^fold: .* row $row hand [1-9][0-9]* stage 1 occupied [1-9] beds $beds rolls 0 " "$tmp/raised.log"
grep -q "^fold: .* row $row hand 0 stage 0 occupied [1-9] beds $beds rolls 0 " "$tmp/raised.log"

# Reassign the hand from the same checkpoint. The new worker
# continues the fold without lifting the ridge or losing a roll.
run relief "$(days 60)" --load "$tmp/binding.castle" --tent-stats \
    --later 0.016666666667 job "$hand" Cook
awk -v hand="$hand" -v row="$row" -v beds="$beds" '
    /^fold:/ && $5==row && !done {
        if ($9<2 || $7==hand || $11 || $15<last) bad++
        if ($7 && $9==2) other[$7]=1
        if (!$7 && $9==3 && $15==beds) done=1
        last=$15
    }
    END {if (bad || length(other)!=1 || !done) exit 1}
' "$tmp/relief.log"
echo "Tent $row had $beds rolls, a borrowed bed and a new worker after an interruption."
rm -rf "$tmp"
