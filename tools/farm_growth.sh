#!/bin/bash
# Keep the first planted strip, add two groups and reload while a hand is digging.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Farm expansion logs kept in $tmp" >&2' ERR

run_farm() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers "${CASTLE_RUN_WORKERS:-2}" --time 7 \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f",s/1440}')" \
        --pile-map --log-hours 12 --save "$tmp/$name.castle" "$@" >"$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}
check_strips() {
    local name=$1 expected=$2
    test "$(grep -c '^field: 2 strip ' "$tmp/$name.log")" -eq "$expected"
    cmp <(grep -E '^(field: 2 strip [123] |seedbed: 2 strip 1 )' "$tmp/start.log") \
        <(grep -E '^(field: 2 strip [123] |seedbed: 2 strip 1 )' "$tmp/$name.log")
}

farm=(831.4 831.4)
# Start a day earlier so the expanded strips still have a sowing
# window after the crew unload the shovels and grade this hillside.
run_farm start 1930 --day 18 --households --winter-store 10 --square 840 840 1 \
    --later 0.1 stockpile-box "${farm[@]}" 3 --later 0.2 farmstead "${farm[@]}"
grep -Eq '^seedbed: 2 strip 1 .* sown 4 of 4 ROOTS$' "$tmp/start.log"
check_strips start 3
grow=(--load "$tmp/start.castle" --later 0 expand-farm "${farm[@]}")
run_farm six 145 "${grow[@]}"
check_strips six 6
grow+=(--later 0.1 expand-farm "${farm[@]}")
run_farm nine 2200 "${grow[@]}"
check_strips nine 9
run_farm pause 145 "${grow[@]}"
grep -Eq '^seedbed: 2 strip [47] turned [1-9]' "$tmp/pause.log"
run_farm again 2055 --load "$tmp/pause.castle"
cmp "$tmp/nine.castle" "$tmp/again.castle"
awk '/^seedbed: 2 strip / {
         if ($10 != $12 || $13 != "ROOTS" || $4 % 3 != 1) exit 1
         planted += $10
         beds++
     }
     /^pile / && $4 == "VEGETABLE_SEED" {stored += $5}
     END {if (beds != 3 || planted + stored != 20) exit 1}' "$tmp/nine.log"
echo "Three, six and nine strips. All three vegetable strips sown, seed balanced, replay identical."
# A grower can keep the first planted strip and ask for longer
# runs independently of the number of strips.
long=(--load "$tmp/start.castle" --later 0 long-strips "${farm[@]}"
      --later 0.05 expand-farm "${farm[@]}" --later 0.1 expand-farm "${farm[@]}")
run_farm long 2200 "${long[@]}"
cmp <(grep -E '^(field|seedbed): 2 strip 1 ' "$tmp/start.log") \
    <(grep -E '^(field|seedbed): 2 strip 1 ' "$tmp/long.log")
test "$(grep -c '^field: 2 strip ' "$tmp/long.log")" -eq 9
grep -Eq '^seedbed: 2 strip [47] turned 252 of 252 sown [1-9] of 9 ROOTS$' "$tmp/long.log"
awk '/^seedbed: 2 strip / {planted += $10}
     /^pile / && $4 == "VEGETABLE_SEED" {stored += $5}
     END {if (planted <= 12 || planted + stored != 20) exit 1}' "$tmp/long.log"
run_farm digging 145 "${long[@]}"
grep -Eq '^seedbed: 2 strip [47] turned [1-9][0-9]* of 252' "$tmp/digging.log"
run_farm resume 2055 --load "$tmp/digging.castle"
cmp "$tmp/long.castle" "$tmp/resume.castle"
run_farm limit 30 --load "$tmp/long.castle" --later 0 short-strips "${farm[@]}"
cmp <(grep '^field: 2 strip ' "$tmp/long.log") <(grep '^field: 2 strip ' "$tmp/limit.log")
echo "Long strips keep the planted ground, use real seed and survive a shorter limit and a restart."
rm -rf "$tmp"
