#!/usr/bin/env bash
# A short winter shortage leaves vacant homes on the second, turned
# street. Check an occupied neighbour first, then take down house nine.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
work=$(mktemp -d)
trap 'if [ "$?" = 0 ]; then rm -rf "$work"; else echo "Hovel removal logs in $work" >&2; fi' EXIT
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-2}" --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f", s/1440}')" \
        --log-hours 12 --save "$work/$name.castle" "$@" >"$work/$name.log" 2>&1 ||
        { tail -6 "$work/$name.log"; return 1; }
}
run street 4320 --day 57 --band 10 --foresters 7 --porters 3 --square 1222 1050 0 \
    --housing-pull 1236 1050 1270 1050 2 --housing-pull 1270 1050 1305 1085 2 \
    --homes-built --supply vegetables 100 --level-stats
grep -Eq '^  level: hovel 9 \(STANDING, .*turned\)' "$work/street.log"
run occupied 72 --load "$work/street.castle" --raze 1 0.1 --duty-stats
grep -q '^raze: house 1 of 10 not marked: it is lived in' "$work/occupied.log"
if grep -Eq '^(strip|razed):' "$work/occupied.log"; then exit 1; fi

order=(--load "$work/street.castle" --raze 9 0.1 --duty-stats)
run full 2880 "${order[@]}"
grep -qx 'raze: house 9 of 10 marked for razing' "$work/full.log"
# Take the checkpoint from a real stroke. A moving hand has the same
# worker, footing and target on consecutive seconds with advancing phase.
tick=$(awk '
    /^strip:/ {
        if (NF != 20 || $2 !~ /^[0-9]+$/ || $4 !~ /^[1-9][0-9]*$/ ||
            $6 != "site" || $7 != 9 || $10 !~ /^(lead|helper)$/ ||
            $11 != "at" || $15 != "to" || $19 != "rung" || $20 !~ /^[0-9]+$/ ||
            $9 !~ /^[01][.][0-9]+$/ || $9 > 1) bad = $0
        for (i=12; i<=18; i++) if (i != 15 && $i !~ /^-?[0-9]+[.][0-9]+$/) bad = $0
        # The lead has the lower member index and is reported first.
        # The receiver waits beside the ladder, then catches the bunch
        # after the roofer starts lifting it. Positions are rounded to mm.
        if ($10 == "helper") {
            if ($20 != 0 || $4 == who || $2 != last[who] || $8 != job) bad = $0
            if ($8 == "LIFT_THATCH" && rung == 9) {
                gap = sqrt(($12 - x)^2 + ($13 - y)^2)
                if (gap < 0.838 || gap > 1.602 || $9 > phase[who]) bad = $0
                # Prefer an active pair on the 30 s world rebuild boundary.
                if (moving && $4 == receiver && $2 == received+1 && $9 > caught &&
                    caught < before && $9 < phase[who] && (!stop || (stop%30 && !(received%30))))
                    stop = received
                receiver = $4
                received = $2
                caught = $9
            }
            next
        }
        who = $4
        job = $8
        x = $12
        y = $13
        rung = $20
        target = $16 FS $17 FS $18
        mark = $8 FS $12 FS $13 FS $14 FS target FS $20
        before = phase[who]
        moving = (who in last && $2 == last[who]+1 && mark == spot[who] && $9 > before)
        if (moving) moved[$8] = 1
        last[who] = $2
        phase[who] = $9
        spot[who] = mark
    }
    END {
        if (bad || !stop || !moved["LIFT_THATCH"] || !moved["LIFT_PANEL"] ||
            !(moved["DRAW_PIN"] || moved["HAUL_TIMBER"])) {
            print "Hovel work failed. Paired rung lift", stop+0, "thatch", moved["LIFT_THATCH"]+0,
                  "panel", moved["LIFT_PANEL"]+0, "pin", moved["DRAW_PIN"]+0,
                  "timber", moved["HAUL_TIMBER"]+0, bad > "/dev/stderr"
            exit 1
        }
        print stop
    }' "$work/full.log")
run active "$tick" "${order[@]}"
run resumed "$((2880-tick))" --load "$work/active.castle" --duty-stats
# The very first paused pose and every stroke after it must agree.
awk -v t="$tick" '/^strip:/ && $2 >= t {$2 -= t; print}' "$work/full.log" >"$work/expected"
awk '/^strip:/ {$2 += 0; print}' "$work/resumed.log" >"$work/actual"
cmp "$work/expected" "$work/actual"
for name in full resumed; do
    grep -qx 'razed: 1 taken down; 2 logs and 13 sheaves came back to the stores' "$work/$name.log"
    grep '^housing:' "$work/$name.log" | tail -1 | grep -q '^housing: 9 standing, 0 being built, 0 without a home,'
done
cmp "$work/full.castle" "$work/resumed.castle"
echo "Occupied home kept. Turned hovel stripped and salvaged once, matching restart on a rung at $tick s."
