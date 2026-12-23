#!/bin/bash
# The first stockhand exchange in the standard settlement with faster wear.
# Split the same 200 seconds on the walk out, at handover and on the walk back.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export LC_ALL=C

tools/task_tools.sh

# This courier intercept uses the original day-15 duties, walking times
# and west road cuts. Keep basket trips for this recorded schedule.
# The turn into the first stable, the early crew assignments
# and the extra walk across the lane change which roll wears out
# while Odo is available.
recorded=(--no-task-tools --no-path-bends --no-timber-clearance --earth-loads
          --no-work-crews --no-pastures --no-wall-joins --no-pen-banks --no-cart-tracks --no-whole-bushes
          --no-door-treads --no-landing-walls)
# The live schedule gets its own exchange and reload in task_tools.sh.
resume() {
    local name=$1 from=$2 seconds=$3 days
    shift 3
    days=$(awk -v seconds="$seconds" 'BEGIN {printf "%.12f", seconds / 1440}')
    "${BIN:-./bin}/colony_run" --seed 1 "${recorded[@]}" --load "$tmp/$from.castle" --days "$days" \
        --workers 2 --hands-stats --tool-stats --save "$tmp/$name.castle" "$@" \
        >"$tmp/$name.log" 2>&1 || { tail -12 "$tmp/$name.log"; exit 1; }
}

expect() {
    grep -Eq "$2" "$tmp/$1.log" || {
        echo "FAIL in $1, expected $2"
        tail -12 "$tmp/$1.log"
        exit 1
    }
}

tools/today_run.sh 15 "${recorded[@]}" --tool-wear-rate 64 --workers 2 --save "$tmp/start.castle" \
    >"$tmp/start.log" 2>&1 || { tail -12 "$tmp/start.log"; exit 1; }
resume whole start 200
# A short exchange can start and finish between whole-second snapshots.
# Read those actions at tick resolution. Keep a whole-second save in the
# handover itself to verify both parties resume with the right tool.
expect whole '^exchange: tick [0-9]+ Odo SERVICE_TOOL BUILDERS_ROLL$'
expect whole '^exchange: tick [0-9]+ Odo TAKE_TOOL BUILDERS_ROLL$'
expect whole ' Odo GIVE_TOOL .* BUILDERS_ROLL$'
pass=$(awk '/ Odo GIVE_TOOL .* BUILDERS_ROLL$/ {print $2; exit}' "$tmp/whole.log")
expect whole "^hands: $pass s Gilbert RECEIVE_TOOL .* BUILDERS_ROLL$"
expect whole '^exchange: tick [0-9]+ Odo RETURN_TOOL BUILDERS_ROLL$'
expect whole '^tools: serviced [1-9][0-9]*, delivered 1$'
worn=$(awk '/^kit: BUILDERS_ROLL / {print $5 + 0}' "$tmp/whole.log")
expect whole "^kit: BUILDERS_ROLL .*rack $worn $worn $worn, Gilbert 0,"

resume out start "$((pass - 3))"
expect out "^kit: BUILDERS_ROLL .*rack $worn $worn, Gilbert $worn, .*carried by Odo$"
resume exchange out 3
expect exchange '^hands: 3 s Odo GIVE_TOOL .* BUILDERS_ROLL$'
expect exchange '^tools: .*delivered 0$'
resume back exchange 3
expect back "^kit: BUILDERS_ROLL .*rack $worn $worn, Gilbert 0, .*carried by Odo$"
resume end back "$((200 - pass - 3))"
cmp "$tmp/whole.castle" "$tmp/end.castle"
echo "Odo serviced and swapped Gilbert's roll, then returned the worn one. Three reloads matched the straight run."

# Job orders one second into the outbound walk interrupt either participant.
for who in 5 8; do
    resume cancel out 45 --later 0.016666667 job "$who" Gatherer
    expect cancel '^exchange: tick [0-9]+ Odo RETURN_TOOL BUILDERS_ROLL$'
    expect cancel '^tools: .*delivered 0$'
    if [ "$who" = 5 ]; then
        expect cancel "^kit: BUILDERS_ROLL .*rack $worn $worn 0 $worn,"
    else
        expect cancel "^kit: BUILDERS_ROLL .*rack $worn $worn $worn, Gilbert 0,"
    fi
done
echo "Reassigning either worker recovered the spare. Gilbert collected it himself when Odo changed jobs."
