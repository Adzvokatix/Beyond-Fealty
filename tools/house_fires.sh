#!/bin/bash
# One cold seed-1 street with a partly boxed farm. Both optional
# save sections must survive a restart when the fire cover is up.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Hearth logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-2}" --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        --pile-map --hearth-stats --log-hours 6 --save "$tmp/$name.castle" "$@" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
start=(--households --day 52 --square 1222 1050 0 --housing-pull 1236 1050 1296 1050 2
       --homes-built --supply wood 40 --reserve wood 0 --later 0.1 stockpile-box 1210 1050 0
       --later 0.2 farmstead 1210 1050 --later 5 expand-farm 1210 1050)
run street 2880 "${start[@]}" --save-hearth "$tmp/fire"
for moment in HAUL TEND LIT REST; do
    test -s "$tmp/fire-$moment.castle"
done
test "$(grep -c '^field: 4 strip ' "$tmp/street.log")" -ge 4
grep -Eq '^warm bed minutes: [1-9]' "$tmp/street.log"
# Read the observed clock so a different resident can get there first.
t=$(awk '/^hearth:/ {s=$2} /^saved .*fire-TEND.castle / {print s; exit}' "$tmp/street.log")
test "$t" -gt 0
run resumed "$((2880-t))" --load "$tmp/fire-TEND.castle"
cmp "$tmp/street.castle" "$tmp/resumed.castle"
run cold 1440 "${start[@]}" --no-home-fires
test "$(grep -c '^hearth:' "$tmp/cold.log")" = 0
grep -qx 'warm bed minutes: 0' "$tmp/cold.log"
echo "Cold control, fuel pickup, cover, warm sleep and farm after restart at $t s passed."
rm -rf "$tmp"
