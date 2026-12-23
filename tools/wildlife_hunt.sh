#!/usr/bin/env bash
# The families near the player's square are the ones found during survey.
# Keep the camera clear of the hunt decisions. Compare a larger loaded area
# and a restart after the first kill when no wildlife switch is supplied.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Hunt logs and saves kept in $tmp" >&2' ERR

run () {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers 2 --days "$days" "$@" \
        --carcass-stats --nav-stats --log-hours 6 --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -8 "$tmp/$name.log"; return 1; }
}

opening=(--world-deer --households --square 1222 1050 0)
# With the cook still at the first pot the first successful shot is
# on day three. Restart after that kill and follow the family for six
# more days, including three days at the breeding floor.
run straight 9 "${opening[@]}" &
first=$!
run extra 9 "${opening[@]}" --ground-stacks 24 &
second=$!
run loss 3 "${opening[@]}"
run resume 6 --load "$tmp/loss.castle"
wait "$first"
wait "$second"
cmp "$tmp/straight.castle" "$tmp/resume.castle"
cmp "$tmp/straight.castle" "$tmp/extra.castle"

# The chosen seed has one family of five in reach. A hunter leaves the
# breeding group of three. No replacement appears after three days.
grep -q '^wildlife: .* deer across the map, 4 in contact,' "$tmp/loss.log"
grep -q '^colony: .* 4 deer in 1 herds; 1 killed with ' "$tmp/loss.log"
grep -q '^salt: .* 1 deer salted, 0 not, 0 lb of meat lost' "$tmp/loss.log"
grep -q '^colony: 27 in the band, 27 living,.* 3 deer in 1 herds; 2 killed with .* 2 hides stored;' "$tmp/straight.log"
grep -q '^salt: .* 2 deer salted, 0 not, 0 lb of meat lost' "$tmp/straight.log"
grep -q '^camp: .* cooked from [1-9][0-9]* meat' "$tmp/straight.log"
awk '/^wildlife:/ { if (!seen++) start=$2; rest=$2; local_count=$7; if (start!=$2 && $7==0) exit 1 }
     END {exit !(seen>=2 && start>5 && rest==start-2 && local_count==3)}' "$tmp/straight.log"
grep -E '^(state:|wildlife:|nav: the herds|salt:)' "$tmp/straight.log"
echo 'PASS two deer carried home and salted, three spared, same finish with extra ground and on restart'
rm -rf "$tmp"
