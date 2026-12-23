#!/usr/bin/env bash
# Start before work reaches the store. Pick an actual shared stroke
# from this run so a change in delivery times need not break the test.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
work=$(mktemp -d)
trap 'if [ "$?" = 0 ]; then rm -rf "$work"; else echo "Store floor logs in $work" >&2; fi' EXIT
tools/today_run.sh 6 --save "$work/start.castle" >"$work/start.log" 2>&1
run() {
    local name=$1 seconds=$2 from=$3
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-2}" \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f", s/1440}')" \
        --load "$work/$from.castle" --duty-stats --log-hours 12 \
        --save "$work/$name.castle" >"$work/$name.log" 2>&1 ||
        { tail -6 "$work/$name.log"; return 1; }
}
run full 5400 start
tick=$(awk '
    /^board:/ {
        dx=$11-$15
        dy=$12-$16
        span=dx*dx+dy*dy
        if (NF != 19 || $8 != "LAY_BOARD" || $9 < 0 || $9 > 1 ||
            $13 != $17 || span < 0.549^2 || span > 0.821^2 ||
            ($19 != 1 && $19 != 3) || ($19 == 1 ? dx*dx : dy*dy) > 0.071^2)
            bad=$0
        if ($2 == prev && $7 == site) {
            x=$15-u
            y=$16-v
            if (id == $4 || $9 != phase || axis != $19 || ($19 == 1 ? y : x) != 0 ||
                x*x+y*y < 0.999^2) bad=$0
            if (!stop && $9 > 0.1 && $9 < 0.8) stop=$2
        }
        prev=$2
        site=$7
        id=$4
        u=$15
        v=$16
        axis=$19
        phase=$9
        seen[axis]=1
    }
    END {
        if (bad || !stop || !seen[1] || !seen[3]) {
            print "Missing or misaligned shared floor work",bad >"/dev/stderr"
            exit 1
        }
        print stop
    }
' "$work/full.log")
run active "$tick" start
run resumed "$((5400-tick))" active
awk -v t="$tick" '/^board:/ && $2 >= t {$2 -= t; print}' "$work/full.log" >"$work/expected"
awk '/^board:/ {$2 += 0; print}' "$work/resumed.log" >"$work/actual"
cmp "$work/expected" "$work/actual"
cmp "$work/full.castle" "$work/resumed.castle"
echo "Storehouse crew shared the floor. Both hands and saved colony agree after a restart at $tick s."
